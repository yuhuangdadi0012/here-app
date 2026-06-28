import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import {
  FeedEventType,
  MediaStatus,
  MediaType,
  NotificationType,
  PostStatus,
  PostType,
  PostVisibility,
  Prisma
} from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { compare, hash } from 'bcrypt';
import { extname } from 'node:path';
import { MediaProcessingService } from '../media/media-processing.service';
import { MediaStorageService } from '../media/media-storage.service';
import { NotificationsService } from '../notifications/notifications.service';
import { PrismaService } from '../prisma/prisma.service';
import { SafetyService } from '../safety/safety.service';
import { CreatePostDto } from './dto/create-post.dto';
import { FeedEventDto } from './dto/feed-event.dto';
import { PlacePostsDto } from './dto/place-posts.dto';

const IMAGE_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/heic', 'image/heif', 'image/webp']);
const VIDEO_MIME_TYPES = new Set(['video/mp4', 'video/quicktime', 'video/x-m4v']);

const postInclude = {
  user: { select: { id: true, nickname: true, avatarUrl: true } },
  place: { select: { id: true, name: true, province: true, city: true, district: true } },
  mediaAssets: {
    where: { status: MediaStatus.ready },
    select: { id: true, mediaType: true, originalUrl: true, thumbnailUrl: true, hlsUrl: true, status: true }
  }
} satisfies Prisma.PostInclude;

@Injectable()
export class PostsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly storage: MediaStorageService,
    private readonly mediaProcessing: MediaProcessingService,
    private readonly notifications: NotificationsService,
    private readonly safety: SafetyService
  ) {}

  async create(userId: string, dto: CreatePostDto, file?: Express.Multer.File) {
    if (!file) throw new BadRequestException('A photo or video is required');
    const isVideo = VIDEO_MIME_TYPES.has(file.mimetype);
    if (!IMAGE_MIME_TYPES.has(file.mimetype) && !isVideo) throw new BadRequestException('Unsupported media format');

    const place = await this.prisma.place.findUnique({ where: { id: dto.placeId } });
    if (!place) throw new NotFoundException('Place not found');
    const extension = this.safeExtension(file);
    const key = `originals/${userId}/${randomUUID()}${extension}`;
    const stored = await this.storage.storeBuffer(key, file.buffer, file.mimetype);
    const isPrivate = dto.visibility === PostVisibility.private;
    if (dto.visibility === PostVisibility.answer_required && (!dto.accessQuestion || !dto.accessAnswer)) {
      throw new BadRequestException('A question and answer are required');
    }
    if (dto.visibility === PostVisibility.selected_friends && !dto.selectedViewerIds?.length) {
      throw new BadRequestException('Select at least one viewer');
    }
    const isSensitiveLocation = place.isSensitive;
    const latitude = isSensitiveLocation && !isPrivate ? Number(Number(place.latitude).toFixed(2)) : place.latitude;
    const longitude = isSensitiveLocation && !isPrivate ? Number(Number(place.longitude).toFixed(2)) : place.longitude;
    const post = await this.prisma.post.create({
      data: {
        userId,
        type: isVideo ? PostType.video : PostType.photo,
        title: dto.title?.trim(),
        description: dto.description?.trim(),
        visibility: dto.visibility,
        placeId: dto.placeId,
        latitude,
        longitude,
        geohash: isSensitiveLocation && !isPrivate ? null : place.geohash,
        isSensitiveLocation,
        locationPrecision: isSensitiveLocation && !isPrivate ? 2 : 7,
        accessQuestion: dto.visibility === PostVisibility.answer_required ? dto.accessQuestion?.trim() : null,
        accessAnswerHash: dto.visibility === PostVisibility.answer_required ? await hash(dto.accessAnswer!.trim().toLowerCase(), 10) : null,
        shotAt: dto.shotAt ? new Date(dto.shotAt) : new Date(),
        status: isPrivate ? PostStatus.published : PostStatus.pending_review,
        publishedAt: isPrivate ? new Date() : null,
        mediaAssets: {
          create: {
            userId,
            mediaType: isVideo ? MediaType.video : MediaType.image,
            originalUrl: stored.url,
            storageKey: stored.key,
            sizeBytes: file.size,
            status: isVideo ? MediaStatus.processing : MediaStatus.ready
          }
        },
        allowedViewers: dto.visibility === PostVisibility.selected_friends
          ? { create: [...new Set(dto.selectedViewerIds)].map((allowedUserId) => ({ userId: allowedUserId })) }
          : undefined
      },
      include: postInclude
    });
    if (isVideo) {
      const asset = await this.prisma.mediaAsset.findFirstOrThrow({ where: { postId: post.id } });
      await this.mediaProcessing.enqueue({ assetId: asset.id, originalUrl: stored.url });
    }
    return post;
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

  async publicFeed(viewerId?: string) {
    const blockedIds = viewerId ? await this.safety.blockedIds(viewerId) : [];
    const candidates = await this.prisma.post.findMany({
      where: {
        status: PostStatus.published,
        visibility: PostVisibility.public,
        userId: blockedIds.length ? { notIn: blockedIds } : undefined,
        user: { status: 'active' }
      },
      orderBy: { publishedAt: 'desc' },
      take: 150,
      include: postInclude
    });
    const now = Date.now();
    const items = candidates
      .sort((left, right) => this.recommendationScore(right, now) - this.recommendationScore(left, now))
      .slice(0, 60);
    return { items: await this.withLikedState(items, viewerId) };
  }

  async nearby(
    latitude: number,
    longitude: number,
    radiusKm: number,
    timeRange: 'moment' | 'today' | 'week' | 'month' | 'all',
    viewerId?: string
  ) {
    const shotAfter = this.shotAfter(timeRange);
    const candidates = await this.prisma.post.findMany({
      where: {
        status: PostStatus.published,
        visibility: PostVisibility.public,
        isSensitiveLocation: false,
        shotAt: shotAfter ? { gte: shotAfter } : undefined,
        user: { status: 'active', allowNearbyDiscovery: true },
        latitude: { not: null },
        longitude: { not: null }
      },
      orderBy: { publishedAt: 'desc' },
      take: 300,
      include: postInclude
    });
    const preferenceTerms = viewerId ? await this.preferenceTerms(viewerId) : [];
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
      .sort((left, right) => this.nearbyScore(right, preferenceTerms, radiusKm) - this.nearbyScore(left, preferenceTerms, radiusKm))
      .slice(0, 100);
    return { items: await this.withLikedState(items, viewerId) };
  }

  async placePosts(placeId: string, dto: PlacePostsDto, viewerId?: string) {
    const place = await this.prisma.place.findUnique({ where: { id: placeId } });
    if (!place) throw new NotFoundException('Place not found');
    const items = await this.prisma.post.findMany({
      where: {
        placeId,
        status: PostStatus.published,
        shotAt: dto.from || dto.to ? {
          gte: dto.from ? new Date(dto.from) : undefined,
          lte: dto.to ? new Date(dto.to) : undefined
        } : undefined,
        OR: dto.query ? [
          { title: { contains: dto.query, mode: 'insensitive' } },
          { description: { contains: dto.query, mode: 'insensitive' } }
        ] : undefined,
        visibility: { in: [PostVisibility.public, PostVisibility.answer_required, PostVisibility.selected_friends] }
      },
      orderBy: dto.sort === 'hot'
        ? [{ likeCount: 'desc' }, { commentCount: 'desc' }, { publishedAt: 'desc' }]
        : [{ shotAt: 'desc' }, { publishedAt: 'desc' }],
      take: 120,
      include: {
        ...postInclude,
        accessGrants: viewerId ? { where: { userId: viewerId }, select: { id: true } } : false,
        allowedViewers: viewerId ? { where: { userId: viewerId }, select: { id: true } } : false
      }
    });
    const visibleItems = items.flatMap((post) => {
      const owner = viewerId === post.userId;
      const selectedAllowed = post.visibility === PostVisibility.selected_friends
        && (owner || (Array.isArray(post.allowedViewers) && post.allowedViewers.length > 0));
      if (post.visibility === PostVisibility.selected_friends && !selectedAllowed) return [];
      const unlocked = post.visibility !== PostVisibility.answer_required
        || owner
        || (Array.isArray(post.accessGrants) && post.accessGrants.length > 0);
      const { accessAnswerHash: _, accessGrants: __, allowedViewers: ___, ...safePost } = post;
      return [{
        ...safePost,
        locked: !unlocked,
        description: unlocked ? safePost.description : null,
        mediaAssets: unlocked ? safePost.mediaAssets : []
      }];
    });
    return {
      place,
      items: await this.withLikedState(visibleItems, viewerId)
    };
  }

  async unlock(userId: string, postId: string, answer: string) {
    const post = await this.prisma.post.findFirst({
      where: { id: postId, status: PostStatus.published, visibility: PostVisibility.answer_required }
    });
    if (!post?.accessAnswerHash) throw new NotFoundException('Locked post not found');
    if (!await compare(answer.trim().toLowerCase(), post.accessAnswerHash)) {
      throw new BadRequestException('回答不正确，请再想一想');
    }
    await this.prisma.postAccessGrant.upsert({
      where: { postId_userId: { postId, userId } }, update: {}, create: { postId, userId }
    });
    return { unlocked: true };
  }

  async followingFeed(userId: string) {
    const [follows, blockedIds] = await Promise.all([this.prisma.follow.findMany({
      where: { followerId: userId },
      select: { followingId: true }
    }), this.safety.blockedIds(userId)]);
    const items = await this.prisma.post.findMany({
      where: {
        userId: { in: follows.map(({ followingId }) => followingId).filter((id) => !blockedIds.includes(id)) },
        status: PostStatus.published,
        visibility: PostVisibility.public
      },
      orderBy: { publishedAt: 'desc' },
      take: 100,
      include: postInclude
    });
    return { items: await this.withLikedState(items, userId) };
  }

  async toggleLike(userId: string, postId: string) {
    const post = await this.accessiblePost(postId, userId);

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
      await transaction.feedEvent.create({ data: { userId, postId, eventType: FeedEventType.like } });
      await this.notifications.create({
        recipientId: post.userId,
        actorId: userId,
        postId,
        type: NotificationType.like,
        title: '收到新的赞',
        body: '有人赞了你留在这个地点的内容'
      });
      return { liked: true, likeCount: updated.likeCount };
    });
  }

  async comments(postId: string, viewerId?: string) {
    await this.accessiblePost(postId, viewerId);
    const blockedIds = viewerId ? await this.safety.blockedIds(viewerId) : [];
    const items = await this.prisma.comment.findMany({
      where: { postId, userId: blockedIds.length ? { notIn: blockedIds } : undefined },
      orderBy: { createdAt: 'asc' },
      take: 200,
      include: {
        user: { select: { id: true, nickname: true, avatarUrl: true } },
        parent: { select: { id: true, user: { select: { id: true, nickname: true, avatarUrl: true } } } },
        likes: viewerId ? { where: { userId: viewerId }, select: { id: true } } : false
      }
    });
    return {
      items: items.map(({ likes, ...item }) => ({
        ...item,
        liked: Array.isArray(likes) && likes.length > 0
      }))
    };
  }

  async addComment(userId: string, postId: string, text: string, parentId?: string) {
    const post = await this.accessiblePost(postId, userId);
    if (parentId) {
      const parent = await this.prisma.comment.findFirst({ where: { id: parentId, postId } });
      if (!parent) throw new BadRequestException('Reply target is not part of this post');
    }
    return this.prisma.$transaction(async (transaction) => {
      const comment = await transaction.comment.create({
        data: { userId, postId, parentId, text: text.trim() },
        include: {
          user: { select: { id: true, nickname: true, avatarUrl: true } },
          parent: { select: { id: true, user: { select: { id: true, nickname: true, avatarUrl: true } } } }
        }
      });
      await transaction.post.update({
        where: { id: postId },
        data: { commentCount: { increment: 1 } }
      });
      await transaction.feedEvent.create({ data: { userId, postId, eventType: FeedEventType.comment } });
      await this.notifications.create({
        recipientId: post.userId,
        actorId: userId,
        postId,
        type: NotificationType.comment,
        title: '收到新评论',
        body: text.trim().slice(0, 80)
      });
      return { ...comment, liked: false };
    });
  }

  async toggleCommentLike(userId: string, commentId: string) {
    const comment = await this.prisma.comment.findUnique({ where: { id: commentId } });
    if (!comment) throw new NotFoundException('Comment not found');
    await this.accessiblePost(comment.postId, userId);
    return this.prisma.$transaction(async (transaction) => {
      const existing = await transaction.commentLike.findUnique({
        where: { userId_commentId: { userId, commentId } }
      });
      if (existing) {
        await transaction.commentLike.delete({ where: { id: existing.id } });
        await transaction.comment.updateMany({
          where: { id: commentId, likeCount: { gt: 0 } },
          data: { likeCount: { decrement: 1 } }
        });
        const updated = await transaction.comment.findUniqueOrThrow({ where: { id: commentId } });
        return { liked: false, likeCount: updated.likeCount };
      }
      await transaction.commentLike.create({ data: { userId, commentId } });
      const updated = await transaction.comment.update({
        where: { id: commentId }, data: { likeCount: { increment: 1 } }
      });
      return { liked: true, likeCount: updated.likeCount };
    });
  }

  async registerShare(userId: string, postId: string) {
    await this.accessiblePost(postId, userId);
    const updated = await this.prisma.post.update({
      where: { id: postId },
      data: { shareCount: { increment: 1 } }
    });
    await this.prisma.feedEvent.create({ data: { userId, postId, eventType: FeedEventType.share } });
    return { shareCount: updated.shareCount };
  }

  async trackEvent(userId: string, postId: string, dto: FeedEventDto) {
    await this.accessiblePost(postId, userId);
    const event = await this.prisma.feedEvent.create({
      data: {
        userId,
        postId,
        eventType: dto.eventType,
        durationMs: dto.durationMs,
        metadata: dto.metadata as Prisma.InputJsonValue | undefined
      }
    });
    if (dto.eventType === FeedEventType.impression) {
      await this.prisma.post.update({ where: { id: postId }, data: { viewCount: { increment: 1 } } });
    }
    return { id: event.id };
  }

  private async accessiblePost(postId: string, viewerId?: string) {
    const post = await this.prisma.post.findFirst({
      where: {
        id: postId,
        status: PostStatus.published,
        OR: viewerId ? [
          { visibility: PostVisibility.public },
          { userId: viewerId },
          { visibility: PostVisibility.answer_required, accessGrants: { some: { userId: viewerId } } },
          { visibility: PostVisibility.selected_friends, allowedViewers: { some: { userId: viewerId } } }
        ] : [{ visibility: PostVisibility.public }]
      }
    });
    if (!post) throw new NotFoundException('Post not found or not available');
    return post;
  }

  private async withLikedState<T extends { id: string }>(items: T[], viewerId?: string) {
    if (!viewerId || items.length === 0) return items.map((item) => ({ ...item, liked: false }));
    const likes = await this.prisma.postLike.findMany({
      where: { userId: viewerId, postId: { in: items.map(({ id }) => id) } },
      select: { postId: true }
    });
    const likedIds = new Set(likes.map(({ postId }) => postId));
    return items.map((item) => ({ ...item, liked: likedIds.has(item.id) }));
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

    const updated = await this.prisma.post.update({
      where: { id: postId },
      data: action === 'approve'
        ? { status: PostStatus.published, publishedAt: new Date() }
        : { status: PostStatus.rejected, publishedAt: null },
      include: postInclude
    });
    await this.notifications.create({
      recipientId: existingPost.userId,
      postId,
      type: NotificationType.moderation,
      title: action === 'approve' ? '内容审核通过' : '内容未通过审核',
      body: action === 'approve' ? '这段地点记忆已进入推荐和地图。' : '请检查内容后重新提交。'
    });
    return updated;
  }

  private safeExtension(file: Express.Multer.File) {
    const originalExtension = extname(file.originalname).toLowerCase();
    if (/^\.(jpe?g|png|heic|heif|webp|mp4|mov|m4v)$/.test(originalExtension)) return originalExtension;
    if (VIDEO_MIME_TYPES.has(file.mimetype)) return file.mimetype === 'video/quicktime' ? '.mov' : '.mp4';
    return file.mimetype === 'image/png' ? '.png' : '.jpg';
  }

  private async preferenceTerms(userId: string) {
    const [user, events] = await Promise.all([
      this.prisma.user.findUnique({ where: { id: userId }, select: { interests: true } }),
      this.prisma.feedEvent.findMany({
        where: { userId, eventType: { in: [FeedEventType.like, FeedEventType.view_complete, FeedEventType.share] } },
        orderBy: { createdAt: 'desc' },
        take: 80,
        include: { post: { select: { title: true, description: true, place: { select: { name: true, city: true } } } } }
      })
    ]);
    const eventTerms = events
      .flatMap(({ post }) => [post.title, post.description, post.place?.name, post.place?.city])
      .filter((term): term is string => Boolean(term));
    return [...new Set([...(user?.interests ?? []), ...eventTerms.filter((term): term is string => Boolean(term))])]
      .map((term) => term.toLowerCase())
      .slice(0, 40);
  }

  private nearbyScore(
    post: { title: string | null; description: string | null; likeCount: number; commentCount: number; shareCount: number; publishedAt: Date | null; distanceMeters: number; place: { name: string; city: string | null } | null },
    preferenceTerms: string[],
    radiusKm: number
  ) {
    const text = [post.title, post.description, post.place?.name, post.place?.city].filter(Boolean).join(' ').toLowerCase();
    const interestScore = preferenceTerms.reduce((score, term) => score + (text.includes(term) ? 18 : 0), 0);
    const heatScore = Math.log1p(post.likeCount * 2 + post.commentCount * 3 + post.shareCount * 5) * 16;
    const ageHours = Math.max(0, Date.now() - (post.publishedAt?.getTime() ?? Date.now())) / 3_600_000;
    const distanceScore = Math.max(0, 24 * (1 - post.distanceMeters / Math.max(1, radiusKm * 1000)));
    return interestScore + heatScore + distanceScore - Math.min(36, ageHours * 0.08);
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

  private shotAfter(range: 'moment' | 'today' | 'week' | 'month' | 'all') {
    const now = new Date();
    if (range === 'all') return null;
    if (range === 'moment') return new Date(now.getTime() - 24 * 60 * 60 * 1000);
    if (range === 'today') return new Date(now.getFullYear(), now.getMonth(), now.getDate());
    if (range === 'week') return new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);
    return new Date(now.getFullYear(), now.getMonth() - 1, now.getDate());
  }
}
