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
    const items = await this.prisma.post.findMany({
      where: { status: PostStatus.published, visibility: PostVisibility.public },
      orderBy: { publishedAt: 'desc' },
      take: 50,
      include: postInclude
    });
    return { items };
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
}
