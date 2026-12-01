import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { FeedEventType, MediaStatus, PostStatus, PostVisibility, Prisma } from '@prisma/client';
import { createHash, randomUUID } from 'node:crypto';
import Redis from 'ioredis';
import { FeedQueryDto } from '../posts/dto/feed-query.dto';
import { publicPost } from '../posts/public-post';
import { PrismaService } from '../prisma/prisma.service';
import { SafetyService } from '../safety/safety.service';
import { recommendationConfig, RecommendationConfig } from './recommendation.config';

const recommendationPostInclude = {
  user: { select: { id: true, nickname: true, avatarUrl: true } },
  place: { select: { id: true, name: true, province: true, city: true, district: true } },
  mediaAssets: {
    where: { status: MediaStatus.ready },
    select: {
      id: true,
      mediaType: true,
      originalUrl: true,
      thumbnailUrl: true,
      hlsUrl: true,
      duration: true,
      status: true
    }
  }
} satisfies Prisma.PostInclude;

type RecommendationPost = Prisma.PostGetPayload<{ include: typeof recommendationPostInclude }>;
type ScoreMap = Record<string, number>;
type UserProfile = {
  shortTerm: ScoreMap;
  mediumTerm: ScoreMap;
  longTerm: ScoreMap;
  negativeSignals: ScoreMap;
  creatorAffinities: ScoreMap;
  locationAffinities: ScoreMap;
  averageWatchRatio: number;
  eventCount: number;
};
type QualitySignal = {
  impressions: number;
  completions: number;
  positive: number;
  negative: number;
  watchRatioTotal: number;
  watchRatioCount: number;
};
type ScoreBreakdown = {
  interest: number;
  watchQuality: number;
  creator: number;
  social: number;
  location: number;
  freshness: number;
  engagement: number;
  exploration: number;
  negative: number;
};
type ScoredCandidate = {
  post: RecommendationPost;
  score: number;
  breakdown: ScoreBreakdown;
  recallSources: string[];
  reason: string;
  isExploration: boolean;
};

const POSITIVE_EVENTS = new Set<FeedEventType>([
  FeedEventType.like,
  FeedEventType.comment,
  FeedEventType.share,
  FeedEventType.favorite,
  FeedEventType.follow,
  FeedEventType.replay,
  FeedEventType.view_complete,
  FeedEventType.creator_profile_visit,
  FeedEventType.location_click
]);
const NEGATIVE_EVENTS = new Set<FeedEventType>([
  FeedEventType.rapid_skip,
  FeedEventType.skip,
  FeedEventType.not_interested,
  FeedEventType.hide,
  FeedEventType.block_creator,
  FeedEventType.report
]);

@Injectable()
export class RecommendationService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(RecommendationService.name);
  private readonly settings: RecommendationConfig;
  private readonly localProfiles = new Map<string, { expiresAt: number; profile: UserProfile }>();
  private redis?: Redis;

  constructor(
    private readonly prisma: PrismaService,
    private readonly safety: SafetyService,
    config: ConfigService
  ) {
    this.settings = recommendationConfig(config);
    const redisUrl = config.get<string>('REDIS_URL');
    if (redisUrl) {
      this.redis = new Redis(redisUrl, {
        lazyConnect: true,
        enableOfflineQueue: false,
        maxRetriesPerRequest: 1,
        connectTimeout: 500,
        retryStrategy: () => null
      });
    }
  }

  async onModuleInit() {
    if (!this.redis) return;
    try {
      await this.redis.connect();
    } catch {
      this.logger.warn('Recommendation profile cache unavailable; continuing with PostgreSQL');
      this.redis.disconnect(false);
      this.redis = undefined;
    }
  }

  async onModuleDestroy() {
    if (this.redis) await this.redis.quit().catch(() => this.redis?.disconnect(false));
  }

  async feed(viewerId: string | undefined, query: FeedQueryDto) {
    const recommendationId = randomUUID();
    const session = viewerId ? await this.ensureSession(viewerId, query.sessionId) : null;
    const sessionId = session?.id ?? query.sessionId ?? randomUUID();
    const variant = session?.experimentVariant ?? 'anonymous';
    const blockedIds = viewerId ? await this.safety.blockedIds(viewerId) : [];
    const where = {
        status: PostStatus.published,
        visibility: PostVisibility.public,
        userId: blockedIds.length ? { notIn: blockedIds } : undefined,
        user: { status: 'active' }
    } satisfies Prisma.PostWhereInput;
    const followingIds = viewerId ? await this.followingIds(viewerId) : new Set<string>();
    const candidateLimit = this.settings.candidateLimit;
    const sourceLimit = Math.floor(candidateLimit / (followingIds.size ? 3 : 2));
    const [recent, popular, followed] = await Promise.all([
      this.prisma.post.findMany({
        where, orderBy: [{ publishedAt: 'desc' }, { id: 'asc' }],
        take: sourceLimit, include: recommendationPostInclude
      }),
      this.prisma.post.findMany({
        where, orderBy: [{ likeCount: 'desc' }, { commentCount: 'desc' }, { publishedAt: 'desc' }, { id: 'asc' }],
        take: sourceLimit, include: recommendationPostInclude
      }),
      followingIds.size ? this.prisma.post.findMany({
        where: { AND: [where, { userId: { in: [...followingIds] } }] },
        orderBy: [{ publishedAt: 'desc' }, { id: 'asc' }],
        take: sourceLimit, include: recommendationPostInclude
      }) : Promise.resolve([])
    ]);
    const candidates = [...new Map([...recent, ...popular, ...followed].map((post) => [post.id, post])).values()];

    const [profile, seenIds, qualitySignals] = await Promise.all([
      viewerId ? this.profileFor(viewerId) : Promise.resolve(this.emptyProfile()),
      viewerId ? this.seenPostIds(viewerId) : Promise.resolve(new Set<string>()),
      this.qualitySignals(candidates.map((post) => post.id))
    ]);
    const freshCandidates = candidates.filter((post) => !seenIds.has(post.id));
    const rank = (pool: RecommendationPost[], limit: number) => this.rerank(
      this.scoreCandidates(pool, profile, followingIds, qualitySignals, sessionId, query, variant),
      limit, sessionId, variant
    );
    const ranked = rank(freshCandidates, query.limit);
    if (ranked.length < query.limit) {
      ranked.push(...rank(candidates.filter((post) => seenIds.has(post.id)), query.limit - ranked.length));
    }
    const likedIds = viewerId ? await this.likedIds(viewerId, ranked.map(({ post }) => post.id)) : new Set<string>();

    if (viewerId && session) {
      await this.prisma.recommendationImpression.createMany({
        data: ranked.map((candidate, position) => ({
          recommendationId,
          sessionId: session.id,
          userId: viewerId,
          postId: candidate.post.id,
          position,
          recallSources: candidate.recallSources,
          primaryReason: candidate.reason,
          score: candidate.score,
          scoreBreakdown: candidate.breakdown,
          algorithmVersion: this.settings.algorithmVersion,
          experimentVariant: variant,
          isExploration: candidate.isExploration
        }))
      });
    }

    return {
      items: ranked.map((candidate, position) => ({
        ...publicPost(candidate.post, viewerId),
        liked: likedIds.has(candidate.post.id),
        recommendation: {
          recommendationId,
          sessionId,
          position,
          source: candidate.recallSources[0] ?? 'trending',
          reason: candidate.reason,
          algorithmVersion: this.settings.algorithmVersion,
          experimentVariant: variant,
          exploration: candidate.isExploration
        }
      })),
      recommendationId,
      sessionId,
      algorithmVersion: this.settings.algorithmVersion,
      experimentVariant: variant
    };
  }

  async eventContext(userId: string, postId: string, recommendationId?: string, sessionId?: string) {
    if (!recommendationId || !sessionId) return null;
    return this.prisma.recommendationImpression.findFirst({
      where: { userId, postId, recommendationId, sessionId },
      select: { sessionId: true, recommendationId: true, position: true, algorithmVersion: true }
    });
  }

  async invalidateProfile(userId: string) {
    this.localProfiles.delete(userId);
    if (this.redis) await this.redis.del(this.profileCacheKey(userId)).catch(() => undefined);
  }

  private async ensureSession(userId: string, requestedId?: string) {
    const variant = this.variantFor(userId);
    if (requestedId) {
      const existing = await this.prisma.recommendationSession.findUnique({ where: { id: requestedId } });
      if (existing?.userId === userId) {
        return this.prisma.recommendationSession.update({
          where: { id: requestedId },
          data: { lastActivityAt: new Date(), algorithmVersion: this.settings.algorithmVersion }
        });
      }
      if (!existing) {
        return this.prisma.recommendationSession.create({
          data: { id: requestedId, userId, algorithmVersion: this.settings.algorithmVersion, experimentVariant: variant }
        });
      }
    }
    return this.prisma.recommendationSession.create({
      data: { userId, algorithmVersion: this.settings.algorithmVersion, experimentVariant: variant }
    });
  }

  private variantFor(userId: string) {
    return this.hashUnit(`${userId}:variant`) < 0.1 ? 'explore_10' : 'control';
  }

  private async followingIds(userId: string) {
    const rows = await this.prisma.follow.findMany({ where: { followerId: userId }, select: { followingId: true } });
    return new Set(rows.map(({ followingId }) => followingId));
  }

  private async seenPostIds(userId: string) {
    const viewedAfter = new Date(Date.now() - this.settings.seenWindowHours * 3_600_000);
    const viewed = await this.prisma.feedEvent.findMany({
      where: { userId, createdAt: { gte: viewedAfter } },
      orderBy: { createdAt: 'desc' },
      select: { postId: true },
      take: 1_000
    });
    return new Set(viewed.map(({ postId }) => postId));
  }

  private async likedIds(userId: string, postIds: string[]) {
    if (!postIds.length) return new Set<string>();
    const rows = await this.prisma.postLike.findMany({
      where: { userId, postId: { in: postIds } },
      select: { postId: true }
    });
    return new Set(rows.map(({ postId }) => postId));
  }

  private async qualitySignals(postIds: string[]) {
    const signals = new Map<string, QualitySignal>();
    if (!postIds.length) return signals;
    const events = await this.prisma.feedEvent.findMany({
      where: { postId: { in: postIds }, createdAt: { gte: new Date(Date.now() - 30 * 24 * 3_600_000) } },
      select: { postId: true, eventType: true, watchRatio: true },
      orderBy: { createdAt: 'desc' },
      take: 10_000
    });
    for (const event of events) {
      const signal = signals.get(event.postId) ?? {
        impressions: 0,
        completions: 0,
        positive: 0,
        negative: 0,
        watchRatioTotal: 0,
        watchRatioCount: 0
      };
      if (event.eventType === FeedEventType.impression) signal.impressions += 1;
      if (event.eventType === FeedEventType.view_complete) signal.completions += 1;
      if (POSITIVE_EVENTS.has(event.eventType)) signal.positive += 1;
      if (NEGATIVE_EVENTS.has(event.eventType)) signal.negative += 1;
      if (event.watchRatio != null) {
        signal.watchRatioTotal += Math.min(2, event.watchRatio);
        signal.watchRatioCount += 1;
      }
      signals.set(event.postId, signal);
    }
    return signals;
  }

  private async profileFor(userId: string): Promise<UserProfile> {
    const local = this.localProfiles.get(userId);
    if (local && local.expiresAt > Date.now()) return local.profile;
    const cacheKey = this.profileCacheKey(userId);
    if (this.redis) {
      const cached = await this.redis.get(cacheKey).catch(() => null);
      if (cached) {
        const profile = JSON.parse(cached) as UserProfile;
        this.localProfiles.set(userId, { profile, expiresAt: Date.now() + this.settings.profileCacheSeconds * 1_000 });
        return profile;
      }
    }
    const profile = await this.buildProfile(userId);
    this.localProfiles.set(userId, { profile, expiresAt: Date.now() + this.settings.profileCacheSeconds * 1_000 });
    if (this.redis) {
      await this.redis.set(cacheKey, JSON.stringify(profile), 'EX', this.settings.profileCacheSeconds).catch(() => undefined);
    }
    return profile;
  }

  private async buildProfile(userId: string): Promise<UserProfile> {
    const [user, events] = await Promise.all([
      this.prisma.user.findUnique({ where: { id: userId }, select: { interests: true, city: true } }),
      this.prisma.feedEvent.findMany({
        where: { userId, createdAt: { gte: new Date(Date.now() - 90 * 24 * 3_600_000) } },
        orderBy: { createdAt: 'desc' },
        take: 800,
        select: {
          eventType: true,
          createdAt: true,
          watchRatio: true,
          durationMs: true,
          post: {
            select: {
              userId: true,
              contentType: true,
              title: true,
              description: true,
              place: { select: { name: true, city: true } }
            }
          }
        }
      })
    ]);
    const profile = this.emptyProfile();
    for (const interest of user?.interests ?? []) {
      this.add(profile.mediumTerm, this.normalize(interest), 1.5);
      this.add(profile.longTerm, this.normalize(interest), 2.5);
    }
    if (user?.city) this.add(profile.locationAffinities, this.normalize(user.city), 2);

    let watchTotal = 0;
    let watchCount = 0;
    for (const event of events) {
      const weight = this.eventWeight(event.eventType, event.watchRatio, event.durationMs);
      const ageHours = Math.max(0, Date.now() - event.createdAt.getTime()) / 3_600_000;
      const tags = this.postTags(event.post);
      if (weight !== 0) {
        for (const tag of tags) {
          if (weight > 0) {
            this.add(profile.shortTerm, tag, weight * this.decay(ageHours, 6));
            this.add(profile.mediumTerm, tag, weight * this.decay(ageHours, 7 * 24));
            this.add(profile.longTerm, tag, weight * this.decay(ageHours, 45 * 24));
          } else {
            this.add(profile.negativeSignals, tag, -weight * this.decay(ageHours, 14 * 24));
          }
        }
        this.add(profile.creatorAffinities, event.post.userId, weight * this.decay(ageHours, 30 * 24));
        if (event.post.place?.city) {
          this.add(profile.locationAffinities, this.normalize(event.post.place.city), weight * this.decay(ageHours, 30 * 24));
        }
      }
      if (event.watchRatio != null) {
        watchTotal += Math.min(2, event.watchRatio);
        watchCount += 1;
      }
    }
    profile.shortTerm = this.trimMap(profile.shortTerm, 50);
    profile.mediumTerm = this.trimMap(profile.mediumTerm, 70);
    profile.longTerm = this.trimMap(profile.longTerm, 100);
    profile.negativeSignals = this.trimMap(profile.negativeSignals, 70);
    profile.creatorAffinities = this.trimMap(profile.creatorAffinities, 80);
    profile.locationAffinities = this.trimMap(profile.locationAffinities, 50);
    profile.averageWatchRatio = watchCount ? watchTotal / watchCount : 0;
    profile.eventCount = events.length;

    await this.prisma.recommendationProfile.upsert({
      where: { userId },
      update: { ...profile },
      create: { userId, ...profile }
    });
    return profile;
  }

  private scoreCandidates(
    posts: RecommendationPost[],
    profile: UserProfile,
    followingIds: Set<string>,
    qualitySignals: Map<string, QualitySignal>,
    sessionId: string,
    query: FeedQueryDto,
    variant: string
  ) {
    const maxEngagement = Math.max(1, ...posts.map((post) => post.likeCount * 2 + post.commentCount * 3 + post.shareCount * 5));
    const weights = { ...this.settings.weights };
    if (variant === 'explore_10') {
      weights.exploration += 0.05;
      weights.engagement = Math.max(0, weights.engagement - 0.03);
      weights.interest = Math.max(0, weights.interest - 0.02);
    }
    return posts.map((post): ScoredCandidate => {
      const tags = this.postTags(post);
      const interestRaw = tags.reduce((sum, tag) => sum
        + (profile.shortTerm[tag] ?? 0) * 0.5
        + (profile.mediumTerm[tag] ?? 0) * 0.3
        + (profile.longTerm[tag] ?? 0) * 0.2, 0);
      const negativeRaw = tags.reduce((sum, tag) => sum + (profile.negativeSignals[tag] ?? 0), 0);
      const interest = this.saturate(interestRaw, 4);
      const negative = this.saturate(negativeRaw, 5);
      const creator = this.signedSaturate(profile.creatorAffinities[post.userId] ?? 0, 6);
      const social = followingIds.has(post.userId) ? 1 : 0;
      const location = this.locationScore(post, profile, query);
      const ageHours = Math.max(0, Date.now() - (post.publishedAt?.getTime() ?? post.createdAt.getTime())) / 3_600_000;
      const freshness = Math.exp(-ageHours / (14 * 24));
      const engagement = Math.log1p(post.likeCount * 2 + post.commentCount * 3 + post.shareCount * 5) / Math.log1p(maxEngagement);
      const watchQuality = this.watchQuality(qualitySignals.get(post.id));
      const exploration = this.hashUnit(`${sessionId}:${post.id}`);
      const breakdown = { interest, watchQuality, creator, social, location, freshness, engagement, exploration, negative };
      const score = interest * weights.interest
        + watchQuality * weights.watchQuality
        + creator * weights.creator
        + social * weights.social
        + location * weights.location
        + freshness * weights.freshness
        + engagement * weights.engagement
        + exploration * weights.exploration
        - negative * weights.negative;
      const recallSources = this.recallSources(breakdown, ageHours);
      return {
        post,
        score,
        breakdown,
        recallSources,
        reason: this.reasonFor(recallSources, post),
        isExploration: false
      };
    }).sort((left, right) => right.score - left.score);
  }

  private rerank(candidates: ScoredCandidate[], limit: number, sessionId: string, variant: string) {
    const remaining = [...candidates];
    const selected: ScoredCandidate[] = [];
    const creatorCounts = new Map<string, number>();
    const explorationRate = variant === 'explore_10'
      ? Math.min(0.4, this.settings.explorationRate + 0.1)
      : this.settings.explorationRate;
    while (selected.length < limit && remaining.length) {
      const exploreSlot = this.hashUnit(`${sessionId}:slot:${selected.length}`) < explorationRate;
      let bestIndex = 0;
      let bestScore = Number.NEGATIVE_INFINITY;
      for (let index = 0; index < remaining.length; index += 1) {
        const candidate = remaining[index];
        const creatorCount = creatorCounts.get(candidate.post.userId) ?? 0;
        const lastTwo = selected.slice(-2);
        const categoryRepeat = lastTwo.filter(({ post }) => post.contentType === candidate.post.contentType).length;
        const placeRepeat = candidate.post.placeId
          ? selected.slice(-3).filter(({ post }) => post.placeId === candidate.post.placeId).length
          : 0;
        const creatorPenalty = creatorCount >= this.settings.maxCreatorPerBatch ? 0.45 + creatorCount * 0.08 : creatorCount * 0.05;
        const diversityPenalty = categoryRepeat * 0.12 + placeRepeat * 0.07;
        const exploreBonus = exploreSlot ? candidate.breakdown.exploration * 0.3 : 0;
        const adjusted = candidate.score - creatorPenalty - diversityPenalty + exploreBonus;
        if (adjusted > bestScore) {
          bestIndex = index;
          bestScore = adjusted;
        }
      }
      const [chosen] = remaining.splice(bestIndex, 1);
      chosen.isExploration = exploreSlot && chosen.breakdown.exploration > 0.5;
      if (chosen.isExploration && !chosen.recallSources.includes('exploration')) chosen.recallSources.unshift('exploration');
      selected.push(chosen);
      creatorCounts.set(chosen.post.userId, (creatorCounts.get(chosen.post.userId) ?? 0) + 1);
    }
    return selected;
  }

  private watchQuality(signal?: QualitySignal) {
    if (!signal) return 0.38;
    const impressions = signal.impressions + 12;
    const completion = (signal.completions + 2) / impressions;
    const positiveRate = (signal.positive + 2) / impressions;
    const negativeRate = signal.negative / impressions;
    const watchRatio = signal.watchRatioCount ? signal.watchRatioTotal / signal.watchRatioCount : 0.45;
    return this.clamp(watchRatio * 0.4 + completion * 0.25 + positiveRate * 0.35 - negativeRate * 0.7, 0, 1);
  }

  private locationScore(post: RecommendationPost, profile: UserProfile, query: FeedQueryDto) {
    const cityAffinity = post.place?.city ? this.saturate(profile.locationAffinities[this.normalize(post.place.city)] ?? 0, 4) : 0;
    if (query.latitude == null || query.longitude == null || post.latitude == null || post.longitude == null) return cityAffinity;
    const distance = this.distanceKm(query.latitude, query.longitude, Number(post.latitude), Number(post.longitude));
    return Math.max(cityAffinity, Math.exp(-distance / 450));
  }

  private recallSources(score: ScoreBreakdown, ageHours: number) {
    const sources: string[] = [];
    if (score.social > 0) sources.push('following');
    if (score.interest > 0.18) sources.push('interest');
    if (score.creator > 0.15) sources.push('creator');
    if (score.location > 0.35) sources.push('location');
    if (score.watchQuality > 0.48 || score.engagement > 0.55) sources.push('trending');
    if (ageHours < 72) sources.push('fresh');
    if (!sources.length) sources.push('discovery');
    return sources;
  }

  private reasonFor(sources: string[], post: RecommendationPost) {
    if (sources.includes('following')) return `你关注的 ${post.user.nickname} 发布了新内容`;
    if (sources.includes('interest')) return `符合你最近关注的${this.contentTypeLabel(post.contentType)}`;
    if (sources.includes('location') && publicPost(post).place?.city) return `来自你可能感兴趣的${post.place?.city}`;
    if (sources.includes('trending')) return '近期观看和互动质量较高';
    if (sources.includes('fresh')) return '刚发布的新鲜地点记忆';
    return '为你探索不同的地点与故事';
  }

  private contentTypeLabel(contentType: string) {
    const labels: Record<string, string> = {
      travel: '旅行内容',
      daily: '城市日常',
      school: '校园记忆',
      company: '工作地点',
      restaurant: '餐厅体验',
      scenic: '风景地点',
      activity: '活动现场',
      other: '地点故事'
    };
    return labels[contentType] ?? '地点故事';
  }

  private postTags(post: {
    contentType: string;
    title: string | null;
    description: string | null;
    place: { name: string; city: string | null } | null;
  }) {
    const raw = [post.contentType, post.place?.name, post.place?.city, ...this.textTerms(post.title), ...this.textTerms(post.description)];
    return [...new Set(raw.map((value) => this.normalize(value)).filter(Boolean))].slice(0, 14);
  }

  private textTerms(value?: string | null) {
    if (!value) return [];
    return value.split(/[\s,.;:!?，。；：！？、|/]+/u).filter((term) => term.length >= 2 && term.length <= 16).slice(0, 5);
  }

  private eventWeight(eventType: FeedEventType, watchRatio?: number | null, durationMs?: number | null) {
    const weights: Partial<Record<FeedEventType, number>> = {
      [FeedEventType.like]: 3,
      [FeedEventType.comment]: 3.5,
      [FeedEventType.share]: 4.5,
      [FeedEventType.favorite]: 4,
      [FeedEventType.follow]: 4,
      [FeedEventType.replay]: 3.5,
      [FeedEventType.view_complete]: 2.5,
      [FeedEventType.creator_profile_visit]: 1.5,
      [FeedEventType.location_click]: 1.3,
      [FeedEventType.rapid_skip]: -3.5,
      [FeedEventType.skip]: -1.8,
      [FeedEventType.not_interested]: -5,
      [FeedEventType.hide]: -6,
      [FeedEventType.block_creator]: -8,
      [FeedEventType.report]: -10
    };
    if (weights[eventType] != null) return weights[eventType]!;
    if (eventType === FeedEventType.exit || eventType === FeedEventType.watch_progress) {
      if (watchRatio != null) return watchRatio >= 0.85 ? 2 : watchRatio >= 0.45 ? 0.8 : watchRatio < 0.1 ? -1.2 : 0;
      if (durationMs != null) return durationMs >= 8_000 ? 0.8 : durationMs < 1_500 ? -1 : 0;
    }
    return 0;
  }

  private emptyProfile(): UserProfile {
    return {
      shortTerm: {},
      mediumTerm: {},
      longTerm: {},
      negativeSignals: {},
      creatorAffinities: {},
      locationAffinities: {},
      averageWatchRatio: 0,
      eventCount: 0
    };
  }

  private add(map: ScoreMap, key: string, value: number) {
    if (!key || !Number.isFinite(value)) return;
    map[key] = (map[key] ?? 0) + value;
  }

  private trimMap(map: ScoreMap, limit: number) {
    return Object.fromEntries(Object.entries(map)
      .filter(([, value]) => Math.abs(value) > 0.01)
      .sort((left, right) => Math.abs(right[1]) - Math.abs(left[1]))
      .slice(0, limit));
  }

  private normalize(value?: string | null) {
    return value?.trim().toLocaleLowerCase('zh-CN') ?? '';
  }

  private decay(ageHours: number, halfLifeHours: number) {
    return Math.exp(-Math.LN2 * ageHours / halfLifeHours);
  }

  private saturate(value: number, scale: number) {
    return 1 - Math.exp(-Math.max(0, value) / scale);
  }

  private signedSaturate(value: number, scale: number) {
    return Math.sign(value) * (1 - Math.exp(-Math.abs(value) / scale));
  }

  private clamp(value: number, minimum: number, maximum: number) {
    return Math.min(maximum, Math.max(minimum, value));
  }

  private hashUnit(value: string) {
    const hash = createHash('sha256').update(value).digest().readUInt32BE(0);
    return hash / 0xffff_ffff;
  }

  private profileCacheKey(userId: string) {
    return `here:recommendation:profile:${this.settings.algorithmVersion}:${userId}`;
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
