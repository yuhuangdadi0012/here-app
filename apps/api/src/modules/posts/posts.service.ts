import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import type { Response } from 'express';
import {
  FeedEventType,
  LocationVisibilityMode,
  MediaStatus,
  MediaType,
  NotificationType,
  PostContentType,
  PostStatus,
  PostType,
  PostVisibility,
  Prisma
} from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { compare, hash } from 'bcrypt';
import { extname } from 'node:path';
import { MEDIA_AUDIENCE } from '../media/media-links.interceptor';
import { MediaProcessingService } from '../media/media-processing.service';
import { MediaStorageService } from '../media/media-storage.service';
import { NotificationsService } from '../notifications/notifications.service';
import { PrismaService } from '../prisma/prisma.service';
import { RecommendationService } from '../recommendation/recommendation.service';
import { SafetyService } from '../safety/safety.service';
import { CreatePostDto } from './dto/create-post.dto';
import { FeedEventDto } from './dto/feed-event.dto';
import { FeedQueryDto } from './dto/feed-query.dto';
import { MapClustersDto } from './dto/map-clusters.dto';
import { PlacePostsDto } from './dto/place-posts.dto';
import { UpdatePostPrivacyDto } from './dto/update-post-privacy.dto';
import { publicPost } from './public-post';

const IMAGE_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/heic', 'image/heif', 'image/webp']);
const VIDEO_MIME_TYPES = new Set(['video/mp4', 'video/quicktime', 'video/x-m4v']);

const postInclude = {
  user: { select: { id: true, nickname: true, avatarUrl: true } },
  place: { select: { id: true, name: true, province: true, city: true, district: true } },
  mediaAssets: {
    where: { status: MediaStatus.ready },
    select: { id: true, mediaType: true, originalUrl: true, thumbnailUrl: true, hlsUrl: true, duration: true, status: true }
  }
} satisfies Prisma.PostInclude;

@Injectable()
export class PostsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly storage: MediaStorageService,
    private readonly mediaProcessing: MediaProcessingService,
    private readonly notifications: NotificationsService,
    private readonly safety: SafetyService,
    private readonly recommendation: RecommendationService,
    private readonly jwt: JwtService
  ) {}

  async serveMedia(id: string, ticket: string, file: string, range: string | undefined, response: Response) {
    const claims = await this.jwt.verifyAsync<{ assetId: string; viewerId?: string; admin?: boolean; publicOnly?: boolean }>(
      ticket, { audience: MEDIA_AUDIENCE }
    ).catch(() => null);
    if (!claims || claims.assetId !== id) throw new NotFoundException();
    const asset = await this.prisma.mediaAsset.findUnique({
      where: { id }, include: { post: { include: { user: { select: { status: true } } } } }
    });
    if (!asset || asset.post.status === PostStatus.deleted || asset.post.user.status !== 'active') {
      throw new NotFoundException();
    }
    if (claims.publicOnly && (asset.post.status !== PostStatus.published || asset.post.visibility !== PostVisibility.public)) {
      throw new NotFoundException();
    }
    if (claims.viewerId !== asset.userId && !(claims.admin && asset.post.status === PostStatus.pending_review)) {
      await this.accessiblePost(asset.postId, claims.viewerId);
    }
    const source = file === 'original' ? asset.originalUrl
      : file === 'cover.jpg' ? asset.thumbnailUrl
      : file === 'index.m3u8' ? asset.hlsUrl
      : /^segment-\d+\.ts$/.test(file) && asset.hlsUrl ? asset.hlsUrl.replace(/index\.m3u8$/, file)
      : null;
    if (!source) throw new NotFoundException();
    return this.storage.sendMedia(source, range, response);
  }

  async create(userId: string, dto: CreatePostDto, file?: Express.Multer.File) {
    const requestKey = dto.publishRequestId
      ? { userId_publishRequestId: { userId, publishRequestId: dto.publishRequestId } }
      : undefined;
    const existing = requestKey && await this.prisma.post.findUnique({ where: requestKey, include: postInclude });
    if (existing) {
      if (existing.status === PostStatus.deleted) throw new NotFoundException('Post was deleted');
      await this.enqueuePostVideo(existing.id);
      return publicPost(existing, userId);
    }
    if (!file) throw new BadRequestException('A photo or video is required');
    const isVideo = VIDEO_MIME_TYPES.has(file.mimetype);
    if (!IMAGE_MIME_TYPES.has(file.mimetype) && !isVideo) throw new BadRequestException('Unsupported media format');

    const place = await this.prisma.place.findUnique({ where: { id: dto.placeId } });
    if (!place) throw new NotFoundException('Place not found');
    const isPrivate = dto.visibility === PostVisibility.private;
    if (dto.visibility === PostVisibility.answer_required && (!dto.accessQuestion || !dto.accessAnswer)) {
      throw new BadRequestException('A question and answer are required');
    }
    if (dto.visibility === PostVisibility.selected_friends && !dto.selectedViewerIds?.length) {
      throw new BadRequestException('Select at least one viewer');
    }
    const extension = this.safeExtension(file);
    const key = `originals/${userId}/${randomUUID()}${extension}`;
    const stored = await this.storage.storeBuffer(key, file.buffer, file.mimetype);
    const coordinates = this.publicCoordinatesForPlace(place, dto.locationVisibilityMode, isPrivate);
    const post = await this.prisma.post.create({
      data: {
        userId,
        publishRequestId: dto.publishRequestId,
        type: isVideo ? PostType.video : PostType.photo,
        contentType: dto.contentType ?? PostContentType.daily,
        title: dto.title?.trim(),
        description: dto.description?.trim(),
        visibility: dto.visibility,
        locationVisibilityMode: dto.locationVisibilityMode ?? LocationVisibilityMode.precise,
        placeId: dto.placeId,
        latitude: coordinates.latitude,
        longitude: coordinates.longitude,
        geohash: coordinates.geohash,
        isSensitiveLocation: place.isSensitive,
        locationPrecision: coordinates.precision,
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
    }).catch(async (error: unknown) => {
      await this.storage.deleteObject(stored.key);
      if (requestKey && error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
        const duplicate = await this.prisma.post.findUnique({ where: requestKey, include: postInclude });
        if (duplicate && duplicate.status !== PostStatus.deleted) return duplicate;
      }
      throw error;
    });
    await this.enqueuePostVideo(post.id);
    return publicPost(post, userId);
  }

  private async enqueuePostVideo(postId: string) {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: { postId, mediaType: MediaType.video, status: MediaStatus.processing },
      select: { id: true, originalUrl: true }
    });
    if (asset?.originalUrl) await this.mediaProcessing.enqueue({ assetId: asset.id, originalUrl: asset.originalUrl });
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

  async publicFeed(query: FeedQueryDto, viewerId?: string) {
    return this.recommendation.feed(viewerId, query);
  }

  async nearby(
    latitude: number,
    longitude: number,
    radiusKm: number,
    timeRange: 'moment' | 'today' | 'week' | 'month' | 'all',
    sort: 'latest' | 'hot' | 'history',
    viewerId?: string
  ) {
    const blockedIds = viewerId ? await this.safety.blockedIds(viewerId) : [];
    const shotAfter = this.shotAfter(timeRange);
    const point = Prisma.sql`ST_SetSRID(ST_MakePoint(p.longitude::double precision, p.latitude::double precision), 4326)::geography`;
    const origin = Prisma.sql`ST_SetSRID(ST_MakePoint(${longitude}, ${latitude}), 4326)::geography`;
    const ordering = sort === 'history' ? Prisma.sql`p.shot_at ASC NULLS LAST`
      : sort === 'hot' ? Prisma.sql`p.like_count DESC, p.comment_count DESC, p.published_at DESC`
      : Prisma.sql`p.published_at DESC`;
    const nearbyIds = await this.prisma.$queryRaw<{ id: string }[]>`
      SELECT p.id
      FROM posts p JOIN users u ON u.id = p.user_id
      WHERE p.status = 'published' AND p.visibility = 'public'
        AND NOT p.is_sensitive_location AND u.status = 'active' AND u.allow_nearby_discovery
        AND p.latitude IS NOT NULL AND p.longitude IS NOT NULL
        ${shotAfter ? Prisma.sql`AND p.shot_at >= ${shotAfter}` : Prisma.empty}
        ${blockedIds.length ? Prisma.sql`AND p.user_id::text NOT IN (${Prisma.join(blockedIds)})` : Prisma.empty}
        AND ST_DWithin(${point}, ${origin}, ${radiusKm * 1000}, false)
      ORDER BY ${ordering}, p.id
      LIMIT 300
    `;
    const candidates = await this.prisma.post.findMany({
      where: {
        id: { in: nearbyIds.map(({ id }) => id) },
        status: PostStatus.published,
        visibility: PostVisibility.public,
        isSensitiveLocation: false,
        userId: blockedIds.length ? { notIn: blockedIds } : undefined,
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
      .sort((left, right) => this.sortNearby(left, right, preferenceTerms, radiusKm, sort))
      .slice(0, 100);
    return { items: await this.withLikedState(items.map((post) => publicPost(post, viewerId)), viewerId) };
  }

  async mapClusters(dto: MapClustersDto, viewerId?: string) {
    const blockedIds = viewerId ? await this.safety.blockedIds(viewerId) : [];
    const shotAfter = this.shotAfter(dto.timeRange);
    const north = Math.max(dto.north, dto.south);
    const south = Math.min(dto.north, dto.south);
    const cellSize = this.gridSizeForZoom(dto.zoom);
    const longitude = dto.east < dto.west
      ? Prisma.sql`(p.longitude >= ${dto.west} OR p.longitude <= ${dto.east})`
      : Prisma.sql`p.longitude BETWEEN ${dto.west} AND ${dto.east}`;
    const order = dto.sort === 'hot' ? Prisma.sql`p.like_count DESC, p.comment_count DESC, p.published_at DESC`
      : dto.sort === 'history' ? Prisma.sql`p.shot_at ASC NULLS LAST` : Prisma.sql`p.published_at DESC`;
    const clusters = await this.prisma.$queryRaw<{
      row: number; col: number; latitude: number; longitude: number; count: number; previewId: string; placeId: string | null;
    }[]>`
      WITH points AS (
        SELECT p.id, p.latitude, p.longitude,
          CASE WHEN p.location_visibility_mode = 'precise' THEN p.place_id::text END AS place_id,
          floor(p.latitude::double precision / ${cellSize})::int AS row,
          floor(p.longitude::double precision / ${cellSize})::int AS col,
          row_number() OVER (
            PARTITION BY floor(p.latitude::double precision / ${cellSize}), floor(p.longitude::double precision / ${cellSize})
            ORDER BY ${order}, p.id
          ) AS rank
        FROM posts p JOIN users u ON u.id = p.user_id
        WHERE p.status = 'published' AND p.visibility = 'public'
          AND NOT p.is_sensitive_location AND u.status = 'active' AND u.allow_nearby_discovery
          AND p.latitude BETWEEN ${south} AND ${north} AND ${longitude}
          ${shotAfter ? Prisma.sql`AND p.shot_at >= ${shotAfter}` : Prisma.empty}
          ${blockedIds.length ? Prisma.sql`AND p.user_id::text NOT IN (${Prisma.join(blockedIds)})` : Prisma.empty}
          ${dto.contentType !== 'all' ? Prisma.sql`AND p.content_type::text = ${dto.contentType}` : Prisma.empty}
          ${dto.mediaType !== 'all' ? Prisma.sql`AND EXISTS (
            SELECT 1 FROM media_assets m WHERE m.post_id = p.id AND m.status = 'ready' AND m.media_type::text = ${dto.mediaType}
          )` : Prisma.empty}
      )
      SELECT row, col, avg(latitude)::double precision AS latitude, avg(longitude)::double precision AS longitude,
        count(*)::int AS count, max(id::text) FILTER (WHERE rank = 1) AS "previewId",
        mode() WITHIN GROUP (ORDER BY place_id) AS "placeId"
      FROM points GROUP BY row, col ORDER BY count DESC, row, col LIMIT 180
    `;
    const [posts, places] = await Promise.all([
      this.prisma.post.findMany({
        where: { id: { in: clusters.map(({ previewId }) => previewId) }, status: PostStatus.published,
          visibility: PostVisibility.public, isSensitiveLocation: false, user: { status: 'active', allowNearbyDiscovery: true } },
        include: postInclude
      }),
      this.prisma.place.findMany({
        where: { id: { in: clusters.flatMap(({ placeId }) => placeId ? [placeId] : []) }, isSensitive: false },
        select: postInclude.place.select
      })
    ]);
    const byPost = new Map(posts.map((post) => [post.id, post]));
    const byPlace = new Map(places.map((place) => [place.id, place]));
    const items = clusters.flatMap(({ row, col, latitude, longitude, count, previewId, placeId }) => {
      const previewPost = byPost.get(previewId);
      if (!previewPost) return [];
      return [{
        gridId: `z${Math.round(dto.zoom)}:${row}:${col}`,
        latitude, longitude, count,
        dominantPlace: placeId ? byPlace.get(placeId) ?? null : null,
        previewMedia: previewPost.mediaAssets[0] ?? null,
        previewPost: publicPost(previewPost, viewerId)
      }];
    });

    return { items };
  }

  async placePosts(placeId: string, dto: PlacePostsDto, viewerId?: string) {
    const place = await this.prisma.place.findUnique({ where: { id: placeId } });
    if (!place) throw new NotFoundException('Place not found');
    const blockedIds = viewerId ? await this.safety.blockedIds(viewerId) : [];
    const items = await this.prisma.post.findMany({
      where: {
        placeId,
        userId: blockedIds.length ? { notIn: blockedIds } : undefined,
        status: PostStatus.published,
        shotAt: dto.from || dto.to ? {
          gte: dto.from ? new Date(dto.from) : undefined,
          lte: dto.to ? new Date(dto.to) : undefined
        } : undefined,
        OR: dto.query ? [
          { title: { contains: dto.query, mode: 'insensitive' } },
          { description: { contains: dto.query, mode: 'insensitive' } },
          { contentType: this.contentTypeForQuery(dto.query) }
        ].filter(Boolean) as Prisma.PostWhereInput[] : undefined,
        AND: [
          this.visibleWhereForPlace(viewerId),
          { OR: [{ locationVisibilityMode: LocationVisibilityMode.precise }, ...(viewerId ? [{ userId: viewerId }] : [])] },
          dto.sort === 'mine' && viewerId ? { userId: viewerId } : {}
        ]
      },
      orderBy: dto.sort === 'hot'
        ? [{ likeCount: 'desc' }, { commentCount: 'desc' }, { publishedAt: 'desc' }]
        : dto.sort === 'history'
          ? [{ shotAt: 'asc' }, { publishedAt: 'asc' }]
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
      const { accessGrants: _, allowedViewers: __, ...rest } = post;
      const safePost = publicPost(rest, viewerId);
      return [{
        ...safePost,
        locked: !unlocked,
        description: unlocked ? safePost.description : null,
        mediaAssets: unlocked ? safePost.mediaAssets : [],
        latitude: unlocked ? safePost.latitude : null,
        longitude: unlocked ? safePost.longitude : null,
        geohash: unlocked ? safePost.geohash : null,
        locationPrecision: unlocked ? safePost.locationPrecision : 0
      }];
    });
    return {
      place: this.publicPlace(place),
      items: await this.withLikedState(visibleItems, viewerId)
    };
  }

  async updatePrivacy(userId: string, postId: string, dto: UpdatePostPrivacyDto) {
    const post = await this.prisma.post.findFirst({
      where: { id: postId, userId, status: { not: PostStatus.deleted } },
      include: { place: true }
    });
    if (!post) throw new NotFoundException('Post not found');
    if (dto.visibility === PostVisibility.answer_required && (!dto.accessQuestion || !dto.accessAnswer)) {
      throw new BadRequestException('A question and answer are required');
    }
    if (dto.visibility === PostVisibility.selected_friends && !dto.selectedViewerIds?.length) {
      throw new BadRequestException('Select at least one viewer');
    }

    const isPrivate = dto.visibility === PostVisibility.private;
    const coordinates = post.place
      ? this.publicCoordinatesForPlace(post.place, dto.locationVisibilityMode ?? post.locationVisibilityMode, isPrivate)
      : { latitude: post.latitude, longitude: post.longitude, geohash: post.geohash, precision: post.locationPrecision };

    const updated = await this.prisma.$transaction(async (transaction) => {
      await transaction.postAllowedViewer.deleteMany({ where: { postId } });
      const accessAnswerHash = dto.visibility === PostVisibility.answer_required
        ? await hash(dto.accessAnswer!.trim().toLowerCase(), 10)
        : null;
      return transaction.post.update({
        where: { id: postId },
        data: {
          visibility: dto.visibility,
          locationVisibilityMode: dto.locationVisibilityMode ?? post.locationVisibilityMode,
          latitude: coordinates.latitude,
          longitude: coordinates.longitude,
          geohash: coordinates.geohash,
          locationPrecision: coordinates.precision,
          accessQuestion: dto.visibility === PostVisibility.answer_required ? dto.accessQuestion?.trim() : null,
          accessAnswerHash,
          status: isPrivate ? PostStatus.published : PostStatus.pending_review,
          publishedAt: isPrivate ? new Date() : null,
          allowedViewers: dto.visibility === PostVisibility.selected_friends
            ? { create: [...new Set(dto.selectedViewerIds)].map((allowedUserId) => ({ userId: allowedUserId })) }
            : undefined
        },
        include: postInclude
      });
    });

    return updated;
  }

  async delete(userId: string, postId: string) {
    const post = await this.prisma.post.findFirst({
      where: { id: postId, userId, status: { not: PostStatus.deleted } }
    });
    if (!post) throw new NotFoundException('Post not found');
    await this.prisma.post.update({
      where: { id: postId },
      data: {
        status: PostStatus.deleted,
        deletedAt: new Date(),
        publishedAt: null,
        latitude: null,
        longitude: null,
        geohash: null
      }
    });
    return { deleted: true };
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
    return { items: await this.withLikedState(items.map((post) => publicPost(post, userId)), userId) };
  }

  async toggleLike(userId: string, postId: string) {
    const post = await this.accessiblePost(postId, userId);

    const result = await this.prisma.$transaction(async (transaction) => {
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
    await this.recommendation.invalidateProfile(userId);
    return result;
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
    const result = await this.prisma.$transaction(async (transaction) => {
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
    await this.recommendation.invalidateProfile(userId);
    return result;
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
    await this.recommendation.invalidateProfile(userId);
    return { shareCount: updated.shareCount };
  }

  async trackEvent(userId: string, postId: string, dto: FeedEventDto) {
    await this.accessiblePost(postId, userId);
    const context = await this.recommendation.eventContext(userId, postId, dto.recommendationId, dto.sessionId);
    const watchTimeMs = dto.watchTimeMs ?? dto.durationMs;
    const watchRatio = dto.watchRatio ?? (watchTimeMs != null && dto.mediaDurationMs
      ? Math.min(20, watchTimeMs / dto.mediaDurationMs)
      : undefined);
    const event = await this.prisma.feedEvent.create({
      data: {
        userId,
        postId,
        sessionId: context?.sessionId,
        recommendationId: context?.recommendationId,
        feedPosition: context?.position,
        eventType: dto.eventType,
        durationMs: dto.durationMs,
        watchTimeMs,
        mediaDurationMs: dto.mediaDurationMs,
        watchRatio,
        algorithmVersion: context?.algorithmVersion,
        metadata: dto.metadata as Prisma.InputJsonValue | undefined
      }
    });
    if (dto.eventType === FeedEventType.impression) {
      await this.prisma.post.update({ where: { id: postId }, data: { viewCount: { increment: 1 } } });
    }
    await this.recommendation.invalidateProfile(userId);
    return { id: event.id };
  }

  private async accessiblePost(postId: string, viewerId?: string) {
    const blockedIds = viewerId ? await this.safety.blockedIds(viewerId) : [];
    const post = await this.prisma.post.findFirst({
      where: {
        id: postId,
        userId: blockedIds.length ? { notIn: blockedIds } : undefined,
        status: PostStatus.published,
        OR: viewerId ? [
          { visibility: PostVisibility.public },
          { userId: viewerId },
          { visibility: PostVisibility.friends, user: { followers: { some: { followerId: viewerId } } } },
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

  private sortNearby(
    left: { title: string | null; description: string | null; likeCount: number; commentCount: number; shareCount: number; publishedAt: Date | null; shotAt: Date | null; distanceMeters: number; place: { name: string; city: string | null } | null },
    right: { title: string | null; description: string | null; likeCount: number; commentCount: number; shareCount: number; publishedAt: Date | null; shotAt: Date | null; distanceMeters: number; place: { name: string; city: string | null } | null },
    preferenceTerms: string[],
    radiusKm: number,
    sort: 'latest' | 'hot' | 'history'
  ) {
    if (sort === 'latest') return (right.publishedAt?.getTime() ?? 0) - (left.publishedAt?.getTime() ?? 0);
    if (sort === 'history') return (left.shotAt?.getTime() ?? 0) - (right.shotAt?.getTime() ?? 0);
    return this.nearbyScore(right, preferenceTerms, radiusKm) - this.nearbyScore(left, preferenceTerms, radiusKm);
  }

  private gridSizeForZoom(zoom: number) {
    return Math.max(0.01, 360 / (2 ** Math.min(20, Math.max(1, zoom + 4))));
  }

  private visibleWhereForPlace(viewerId?: string): Prisma.PostWhereInput {
    if (!viewerId) return { visibility: PostVisibility.public };
    return {
      OR: [
        { visibility: PostVisibility.public },
        { userId: viewerId },
        { visibility: PostVisibility.friends, user: { followers: { some: { followerId: viewerId } } } },
        { visibility: PostVisibility.answer_required },
        { visibility: PostVisibility.selected_friends, allowedViewers: { some: { userId: viewerId } } }
      ]
    };
  }

  private contentTypeForQuery(query: string): Prisma.EnumPostContentTypeFilter | undefined {
    const normalized = query.trim().toLowerCase();
    const map: Record<string, PostContentType> = {
      travel: PostContentType.travel,
      '旅行': PostContentType.travel,
      daily: PostContentType.daily,
      '日常': PostContentType.daily,
      school: PostContentType.school,
      '学校': PostContentType.school,
      company: PostContentType.company,
      '公司': PostContentType.company,
      restaurant: PostContentType.restaurant,
      '餐厅': PostContentType.restaurant,
      scenic: PostContentType.scenic,
      '景点': PostContentType.scenic,
      activity: PostContentType.activity,
      '活动': PostContentType.activity,
      other: PostContentType.other,
      '其他': PostContentType.other
    };
    const equals = map[normalized];
    return equals ? { equals } : undefined;
  }

  private publicCoordinatesForPlace(
    place: { latitude: Prisma.Decimal | number; longitude: Prisma.Decimal | number; geohash: string; isSensitive: boolean },
    mode: LocationVisibilityMode,
    isPrivate: boolean
  ) {
    if (mode === LocationVisibilityMode.hidden) {
      return { latitude: null, longitude: null, geohash: null, precision: 0 };
    }
    const shouldFuzz = mode === LocationVisibilityMode.fuzzy || (place.isSensitive && !isPrivate);
    if (shouldFuzz) {
      return {
        latitude: Number(Number(place.latitude).toFixed(2)),
        longitude: Number(Number(place.longitude).toFixed(2)),
        geohash: null,
        precision: 2
      };
    }
    return { latitude: place.latitude, longitude: place.longitude, geohash: place.geohash, precision: 7 };
  }

  private publicPlace<T extends { isSensitive: boolean; address: string | null; latitude: Prisma.Decimal; longitude: Prisma.Decimal; geohash: string }>(place: T) {
    if (!place.isSensitive) return place;
    return {
      ...place,
      address: null,
      latitude: Number(Number(place.latitude).toFixed(2)),
      longitude: Number(Number(place.longitude).toFixed(2)),
      geohash: null
    };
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
