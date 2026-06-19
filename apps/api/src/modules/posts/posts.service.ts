import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { MediaStatus, MediaType, PostStatus, PostVisibility, Prisma } from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { mkdir, unlink, writeFile } from 'node:fs/promises';
import { extname, join } from 'node:path';
import { PrismaService } from '../prisma/prisma.service';
import { CreatePostDto } from './dto/create-post.dto';

const IMAGE_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/heic', 'image/heif', 'image/webp']);

const postInclude = {
  user: { select: { id: true, nickname: true, avatarUrl: true } },
  place: { select: { id: true, name: true, province: true, city: true, district: true } },
  mediaAssets: {
    where: { status: MediaStatus.ready },
    select: { id: true, mediaType: true, originalUrl: true, thumbnailUrl: true }
  }
} satisfies Prisma.PostInclude;

@Injectable()
export class PostsService {
  constructor(private readonly prisma: PrismaService) {}

  async create(userId: string, dto: CreatePostDto, file?: Express.Multer.File) {
    if (!file) throw new BadRequestException('A photo is required');
    if (!IMAGE_MIME_TYPES.has(file.mimetype)) {
      throw new BadRequestException('Unsupported image format');
    }

    const place = await this.prisma.place.findUnique({ where: { id: dto.placeId } });
    if (!place) throw new NotFoundException('Place not found');

    const uploadDirectory = process.env.UPLOAD_DIR ?? join(process.cwd(), 'uploads');
    const extension = this.safeExtension(file);
    const fileName = `${randomUUID()}${extension}`;
    const filePath = join(uploadDirectory, fileName);
    await mkdir(uploadDirectory, { recursive: true });
    await writeFile(filePath, file.buffer);

    try {
      const isPrivate = dto.visibility === PostVisibility.private;
      return await this.prisma.post.create({
        data: {
          userId,
          type: dto.type,
          title: dto.title?.trim(),
          description: dto.description?.trim(),
          visibility: dto.visibility,
          placeId: dto.placeId,
          latitude: place.latitude,
          longitude: place.longitude,
          geohash: place.geohash,
          shotAt: dto.shotAt ? new Date(dto.shotAt) : new Date(),
          status: isPrivate ? PostStatus.published : PostStatus.pending_review,
          publishedAt: isPrivate ? new Date() : null,
          mediaAssets: {
            create: {
              userId,
              mediaType: MediaType.image,
              originalUrl: `/uploads/${fileName}`,
              sizeBytes: file.size,
              status: MediaStatus.ready
            }
          }
        },
        include: postInclude
      });
    } catch (error) {
      await unlink(filePath).catch(() => undefined);
      throw error;
    }
  }

  async mine(userId: string) {
    const items = await this.prisma.post.findMany({
      where: { userId, status: { not: PostStatus.deleted } },
      orderBy: { createdAt: 'desc' },
      take: 500,
      include: postInclude
    });
    return { items };
  }

  async publicFeed() {
    const candidates = await this.prisma.post.findMany({
      where: { status: PostStatus.published, visibility: PostVisibility.public },
      orderBy: { publishedAt: 'desc' },
      take: 150,
      include: postInclude
    });
    const now = Date.now();
    const items = candidates
      .sort((left, right) => this.recommendationScore(right, now) - this.recommendationScore(left, now))
      .slice(0, 60);
    return { items };
  }

  async nearby(latitude: number, longitude: number, radiusKm: number) {
    const candidates = await this.prisma.post.findMany({
      where: {
        status: PostStatus.published,
        visibility: PostVisibility.public,
        latitude: { not: null },
        longitude: { not: null }
      },
      orderBy: { publishedAt: 'desc' },
      take: 300,
      include: postInclude
    });
    const items = candidates
      .map((post) => ({
        ...post,
        distanceMeters: Math.round(this.distanceKm(
          latitude,
          longitude,
          Number(post.latitude),
          Number(post.longitude)
        ) * 1000)
      }))
      .filter(({ distanceMeters }) => distanceMeters <= radiusKm * 1000)
      .sort((left, right) => left.distanceMeters - right.distanceMeters)
      .slice(0, 100);
    return { items };
  }

  async followingFeed(userId: string) {
    const follows = await this.prisma.follow.findMany({
      where: { followerId: userId },
      select: { followingId: true }
    });
    const items = await this.prisma.post.findMany({
      where: {
        userId: { in: follows.map(({ followingId }) => followingId) },
        status: PostStatus.published,
        visibility: PostVisibility.public
      },
      orderBy: { publishedAt: 'desc' },
      take: 100,
      include: postInclude
    });
    return { items };
  }

  async toggleLike(userId: string, postId: string) {
    const post = await this.prisma.post.findFirst({
      where: { id: postId, status: PostStatus.published, visibility: PostVisibility.public }
    });
    if (!post) throw new NotFoundException('Public post not found');

    return this.prisma.$transaction(async (transaction) => {
      const existing = await transaction.postLike.findUnique({
        where: { userId_postId: { userId, postId } }
      });
      if (existing) {
        await transaction.postLike.delete({ where: { id: existing.id } });
        const updated = await transaction.post.update({
          where: { id: postId },
          data: { likeCount: Math.max(0, post.likeCount - 1) }
        });
        return { liked: false, likeCount: updated.likeCount };
      }

      await transaction.postLike.create({ data: { userId, postId } });
      const updated = await transaction.post.update({
        where: { id: postId },
        data: { likeCount: { increment: 1 } }
      });
      return { liked: true, likeCount: updated.likeCount };
    });
  }

  async comments(postId: string) {
    const items = await this.prisma.comment.findMany({
      where: { postId },
      orderBy: { createdAt: 'asc' },
      take: 200,
      include: { user: { select: { id: true, nickname: true, avatarUrl: true } } }
    });
    return { items };
  }

  async addComment(userId: string, postId: string, text: string) {
    const post = await this.prisma.post.findFirst({
      where: { id: postId, status: PostStatus.published, visibility: PostVisibility.public }
    });
    if (!post) throw new NotFoundException('Public post not found');
    return this.prisma.$transaction(async (transaction) => {
      const comment = await transaction.comment.create({
        data: { userId, postId, text: text.trim() },
        include: { user: { select: { id: true, nickname: true, avatarUrl: true } } }
      });
      await transaction.post.update({
        where: { id: postId },
        data: { commentCount: { increment: 1 } }
      });
      return comment;
    });
  }

  async registerShare(postId: string) {
    const post = await this.prisma.post.findFirst({
      where: { id: postId, status: PostStatus.published, visibility: PostVisibility.public }
    });
    if (!post) throw new NotFoundException('Public post not found');
    const updated = await this.prisma.post.update({
      where: { id: postId },
      data: { shareCount: { increment: 1 } }
    });
    return { shareCount: updated.shareCount };
  }

  async pendingReview() {
    const items = await this.prisma.post.findMany({
      where: { status: PostStatus.pending_review },
      orderBy: { createdAt: 'asc' },
      take: 100,
      include: postInclude
    });
    return { items };
  }

  async moderate(postId: string, action: 'approve' | 'reject') {
    const existingPost = await this.prisma.post.findUnique({ where: { id: postId } });
    if (!existingPost || existingPost.status !== PostStatus.pending_review) {
      throw new NotFoundException('Pending post not found');
    }

    return this.prisma.post.update({
      where: { id: postId },
      data: action === 'approve'
        ? { status: PostStatus.published, publishedAt: new Date() }
        : { status: PostStatus.rejected, publishedAt: null },
      include: postInclude
    });
  }

  private safeExtension(file: Express.Multer.File) {
    const originalExtension = extname(file.originalname).toLowerCase();
    if (/^\.(jpe?g|png|heic|heif|webp)$/.test(originalExtension)) return originalExtension;
    return file.mimetype === 'image/png' ? '.png' : '.jpg';
  }

  private recommendationScore(post: { likeCount: number; commentCount: number; shareCount: number; publishedAt: Date | null }, now: number) {
    const ageHours = Math.max(0, now - (post.publishedAt?.getTime() ?? now)) / 3_600_000;
    return post.likeCount * 2 + post.commentCount * 3 + post.shareCount * 4 - ageHours * 0.18;
  }

  private distanceKm(fromLatitude: number, fromLongitude: number, toLatitude: number, toLongitude: number) {
    const radians = (degrees: number) => degrees * Math.PI / 180;
    const latitudeDelta = radians(toLatitude - fromLatitude);
    const longitudeDelta = radians(toLongitude - fromLongitude);
    const a = Math.sin(latitudeDelta / 2) ** 2
      + Math.cos(radians(fromLatitude)) * Math.cos(radians(toLatitude))
      * Math.sin(longitudeDelta / 2) ** 2;
    return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  }
}
