import { Injectable, NotFoundException } from '@nestjs/common';
import { MediaStatus, Place, PlaceType, PostStatus, PostVisibility, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { publicPost } from '../posts/public-post';
import { SafetyService } from '../safety/safety.service';
import { CreatePlaceDto } from './dto/create-place.dto';
import { NearbyPlacesDto } from './dto/nearby-places.dto';
import { PlaceCollectionType } from './dto/place-collection-query.dto';
import { PlaceTimelineDto } from './dto/place-timeline.dto';
import { SearchPlacesDto } from './dto/search-places.dto';
import { encodeGeohash } from './geohash';

type NearbyRow = Place & { distanceMeters: number };

interface AmapPoi {
  name?: string;
  type?: string;
  location?: string;
  pname?: string | string[];
  cityname?: string | string[];
  adname?: string | string[];
  address?: string | string[];
}

interface AmapSearchResponse {
  status?: string;
  pois?: AmapPoi[];
}

const timelinePostInclude = {
  user: { select: { id: true, nickname: true, avatarUrl: true } },
  place: {
    select: {
      id: true,
      name: true,
      province: true,
      city: true,
      district: true
    }
  },
  mediaAssets: {
    where: { status: MediaStatus.ready },
    select: {
      id: true,
      mediaType: true,
      originalUrl: true,
      thumbnailUrl: true,
      hlsUrl: true,
      status: true
    }
  }
} satisfies Prisma.PostInclude;

@Injectable()
export class PlacesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly safety: SafetyService
  ) {}

  async search(dto: SearchPlacesDto) {
    let places = await this.findLocalPlaces(dto);
    if (places.length === 0) {
      await this.importAmapPlaces(dto);
      places = await this.findLocalPlaces(dto);
    }

    return { items: places.map((place) => this.toPublicPlace(place)) };
  }

  private findLocalPlaces(dto: SearchPlacesDto) {
    return this.prisma.place.findMany({
      where: {
        OR: [
          { name: { contains: dto.query, mode: 'insensitive' } },
          { address: { contains: dto.query, mode: 'insensitive' } },
          { district: { contains: dto.query, mode: 'insensitive' } },
          { city: { contains: dto.query, mode: 'insensitive' } }
        ],
        city: dto.city ? { equals: dto.city, mode: 'insensitive' } : undefined
      },
      orderBy: [{ popularityScore: 'desc' }, { name: 'asc' }],
      take: dto.limit,
      include: { _count: { select: { posts: true } } }
    });
  }

  private async importAmapPlaces(dto: SearchPlacesDto) {
    const key = process.env.AMAP_WEB_SERVICE_KEY;
    if (!key || key === 'replace-me') return;

    const url = new URL('https://restapi.amap.com/v3/place/text');
    url.searchParams.set('key', key);
    url.searchParams.set('keywords', dto.query);
    url.searchParams.set('offset', String(Math.min(dto.limit, 20)));
    url.searchParams.set('page', '1');
    url.searchParams.set('extensions', 'base');
    if (dto.city) url.searchParams.set('city', dto.city);

    try {
      const response = await fetch(url, { signal: AbortSignal.timeout(5000) });
      if (!response.ok) return;
      const payload = (await response.json()) as AmapSearchResponse;
      if (payload.status !== '1') return;

      for (const poi of payload.pois ?? []) {
        const [longitude, latitude] = (poi.location ?? '').split(',').map(Number);
        if (!poi.name || !Number.isFinite(latitude) || !Number.isFinite(longitude)) continue;
        const geohash = encodeGeohash(latitude, longitude);
        const existing = await this.prisma.place.findFirst({
          where: {
            name: poi.name,
            geohash: { startsWith: geohash.slice(0, 7) }
          }
        });
        if (existing) continue;

        await this.prisma.place.create({
          data: {
            name: poi.name,
            type: this.inferPlaceType(poi.type),
            country: '中国',
            province: this.amapText(poi.pname),
            city: this.amapText(poi.cityname),
            district: this.amapText(poi.adname),
            address: this.amapText(poi.address),
            latitude,
            longitude,
            geohash
          }
        });
      }
    } catch {
      // Location search remains available from the local cache when AMap is unavailable.
    }
  }

  private amapText(value?: string | string[]) {
    return Array.isArray(value) ? value[0] : value || undefined;
  }

  private inferPlaceType(type?: string): PlaceType {
    if (type?.includes('学校')) return PlaceType.school;
    if (type?.includes('餐饮')) return PlaceType.restaurant;
    if (type?.includes('风景') || type?.includes('景点')) return PlaceType.scenic_spot;
    if (type?.includes('商务住宅') || type?.includes('楼宇')) return PlaceType.building;
    return PlaceType.custom;
  }

  async nearby(dto: NearbyPlacesDto) {
    const radiusMeters = dto.radiusKm * 1000;
    const places = await this.prisma.$queryRaw<NearbyRow[]>(Prisma.sql`
      SELECT
        p.id,
        p.name,
        p.type,
        p.country,
        p.province,
        p.city,
        p.district,
        p.address,
        p.latitude,
        p.longitude,
        p.geohash,
        p.parent_place_id AS "parentPlaceId",
        p.created_by_id AS "createdById",
        p.is_sensitive AS "isSensitive",
        p.popularity_score AS "popularityScore",
        p.created_at AS "createdAt",
        p.updated_at AS "updatedAt",
        ST_DistanceSphere(
          ST_MakePoint(p.longitude::double precision, p.latitude::double precision),
          ST_MakePoint(${dto.longitude}, ${dto.latitude})
        ) AS "distanceMeters"
      FROM places p
      WHERE ST_DWithin(
        ST_SetSRID(ST_MakePoint(p.longitude::double precision, p.latitude::double precision), 4326)::geography,
        ST_SetSRID(ST_MakePoint(${dto.longitude}, ${dto.latitude}), 4326)::geography,
        ${radiusMeters}
      )
      ORDER BY "distanceMeters" ASC, p.popularity_score DESC
      LIMIT ${dto.limit}
    `);

    return {
      items: places.map((place) => ({
        ...this.toPublicPlace(place),
        distanceMeters: Math.round(Number(place.distanceMeters))
      }))
    };
  }

  async getById(id: string) {
    const place = await this.prisma.place.findUnique({
      where: { id },
      include: {
        parentPlace: { select: { id: true, name: true, type: true } },
        childPlaces: {
          orderBy: { popularityScore: 'desc' },
          take: 20,
          select: { id: true, name: true, type: true }
        },
        _count: { select: {
          posts: { where: { status: PostStatus.published, visibility: PostVisibility.public, locationVisibilityMode: 'precise' } },
          childPlaces: true
        } }
      }
    });

    if (!place) throw new NotFoundException('Place not found');
    return this.toPublicPlace(place);
  }

  async library(userId: string) {
    const [collections, posts] = await Promise.all([
      this.prisma.placeCollection.findMany({
        where: { userId, type: { in: ['favorite', 'want_to_go', 'visited'] } },
        include: { place: true },
        orderBy: { createdAt: 'desc' }
      }),
      this.prisma.post.findMany({
        where: {
          userId,
          placeId: { not: null },
          status: { not: PostStatus.deleted }
        },
        orderBy: [{ shotAt: 'desc' }, { createdAt: 'desc' }],
        take: 500,
        select: { place: true, shotAt: true, createdAt: true }
      })
    ]);

    const places = new Map<string, Place>();
    const relationshipTypes = new Map<string, Set<string>>();
    const postCounts = new Map<string, number>();
    const lastVisitedAt = new Map<string, Date>();

    for (const collection of collections) {
      places.set(collection.placeId, collection.place);
      const types = relationshipTypes.get(collection.placeId) ?? new Set<string>();
      types.add(collection.type);
      relationshipTypes.set(collection.placeId, types);
      if (collection.type === 'visited') {
        const previous = lastVisitedAt.get(collection.placeId);
        if (!previous || collection.createdAt > previous) lastVisitedAt.set(collection.placeId, collection.createdAt);
      }
    }

    for (const post of posts) {
      if (!post.place) continue;
      places.set(post.place.id, post.place);
      postCounts.set(post.place.id, (postCounts.get(post.place.id) ?? 0) + 1);
      const visitDate = post.shotAt ?? post.createdAt;
      const previous = lastVisitedAt.get(post.place.id);
      if (!previous || visitDate > previous) lastVisitedAt.set(post.place.id, visitDate);
    }

    const items = Array.from(places.values())
      .map((place) => {
        const types = relationshipTypes.get(place.id) ?? new Set<string>();
        const postCount = postCounts.get(place.id) ?? 0;
        return {
          place: this.toPublicPlace(place),
          states: {
            favorite: types.has('favorite'),
            wantToGo: types.has('want_to_go'),
            visited: types.has('visited') || postCount > 0
          },
          lastVisitedAt: lastVisitedAt.get(place.id) ?? null,
          postCount
        };
      })
      .sort((left, right) => {
        const leftDate = left.lastVisitedAt?.getTime() ?? 0;
        const rightDate = right.lastVisitedAt?.getTime() ?? 0;
        if (leftDate !== rightDate) return rightDate - leftDate;
        return left.place.name.localeCompare(right.place.name, 'zh-CN');
      });

    return {
      items,
      counts: {
        visited: items.filter((item) => item.states.visited).length,
        favorites: items.filter((item) => item.states.favorite).length,
        wantToGo: items.filter((item) => item.states.wantToGo).length
      }
    };
  }

  async memories(userId: string) {
    const now = new Date();
    const posts = await this.prisma.post.findMany({
      where: {
        userId,
        placeId: { not: null },
        shotAt: { not: null },
        status: { not: PostStatus.deleted }
      },
      orderBy: [{ shotAt: 'desc' }, { createdAt: 'desc' }],
      take: 500,
      include: timelinePostInclude
    });

    const priorPosts = posts.filter((post) => post.shotAt && post.shotAt.getFullYear() < now.getFullYear());
    const onThisDay = priorPosts.filter((post) => post.shotAt?.getMonth() === now.getMonth() && post.shotAt?.getDate() === now.getDate()).slice(0, 20);
    const thisMonth = priorPosts.filter((post) => post.shotAt?.getMonth() === now.getMonth() && post.shotAt?.getDate() !== now.getDate()).slice(0, 40);
    const yearGroups = new Map<number, typeof posts>();
    for (const post of posts) {
      if (!post.shotAt) continue;
      const yearPosts = yearGroups.get(post.shotAt.getFullYear()) ?? [];
      yearPosts.push(post);
      yearGroups.set(post.shotAt.getFullYear(), yearPosts);
    }
    const years = Array.from(yearGroups.entries())
      .map(([year, yearPosts]) => ({
        year,
        postCount: yearPosts.length,
        placeCount: new Set(yearPosts.map((post) => post.placeId).filter(Boolean)).size,
        cities: Array.from(new Set(yearPosts.map((post) => post.place?.city).filter((city): city is string => Boolean(city)))).slice(0, 6),
        coverPost: yearPosts[0] ?? null
      }))
      .sort((left, right) => right.year - left.year);

    return { generatedAt: now, onThisDay, thisMonth, years };
  }

  async timeline(id: string, dto: PlaceTimelineDto, viewerId?: string) {
    const place = await this.prisma.place.findUnique({
      where: { id },
      include: { _count: { select: { posts: true, collections: true } } }
    });
    if (!place) throw new NotFoundException('Place not found');

    const dateWhere = this.timelineDateWhere(dto);
    const blockedIds = viewerId ? await this.safety.blockedIds(viewerId) : [];
    const visibleWhere: Prisma.PostWhereInput = {
      AND: [this.visiblePostWhere(viewerId), blockedIds.length ? { userId: { notIn: blockedIds } } : {}]
    };
    const baseWhere: Prisma.PostWhereInput = {
      placeId: id,
      status: PostStatus.published,
      ...dateWhere,
      AND: [visibleWhere, { OR: [{ locationVisibilityMode: 'precise' }, ...(viewerId ? [{ userId: viewerId }] : [])] }]
    };
    const [latest, hot, mine, publicHistory, buckets, relationshipRows, lockedCount, favoriteCount] = await Promise.all([
      this.prisma.post.findMany({
        where: baseWhere,
        orderBy: [{ shotAt: 'desc' }, { publishedAt: 'desc' }],
        take: 30,
        include: timelinePostInclude
      }),
      this.prisma.post.findMany({
        where: baseWhere,
        orderBy: [{ likeCount: 'desc' }, { commentCount: 'desc' }, { publishedAt: 'desc' }],
        take: 30,
        include: timelinePostInclude
      }),
      viewerId
        ? this.prisma.post.findMany({
            where: {
              placeId: id,
              userId: viewerId,
              status: { not: PostStatus.deleted },
              ...dateWhere
            },
            orderBy: [{ shotAt: 'desc' }, { createdAt: 'desc' }],
            take: 30,
            include: timelinePostInclude
          })
        : Promise.resolve([]),
      this.prisma.post.findMany({
        where: {
          placeId: id,
          status: PostStatus.published,
          visibility: PostVisibility.public,
          locationVisibilityMode: 'precise',
          userId: blockedIds.length ? { notIn: blockedIds } : undefined
        },
        orderBy: [{ shotAt: 'asc' }, { publishedAt: 'asc' }],
        take: 60,
        include: timelinePostInclude
      }),
      this.timelineBuckets(id, {
        AND: [visibleWhere, { OR: [{ locationVisibilityMode: 'precise' }, ...(viewerId ? [{ userId: viewerId }] : [])] }]
      }),
      viewerId
        ? this.prisma.placeCollection.findMany({
            where: {
              userId: viewerId,
              placeId: id,
              type: { in: ['favorite', 'want_to_go', 'visited'] }
            },
            select: { type: true }
          })
        : Promise.resolve([]),
      this.prisma.post.count({
        where: {
          placeId: id, status: PostStatus.published, visibility: PostVisibility.answer_required,
          locationVisibilityMode: 'precise', userId: blockedIds.length ? { notIn: blockedIds } : undefined,
          NOT: this.visiblePostWhere(viewerId)
        }
      }),
      this.prisma.placeCollection.count({
        where: { placeId: id, type: 'favorite' }
      })
    ]);

    const relationshipTypes = new Set(relationshipRows.map((row) => row.type));
    const relationships = {
      favorite: relationshipTypes.has('favorite'),
      wantToGo: relationshipTypes.has('want_to_go'),
      visited: relationshipTypes.has('visited') || mine.length > 0,
      visitedManually: relationshipTypes.has('visited')
    };

    return {
      place: this.toPublicPlace(place),
      stats: {
        postCount: buckets.all,
        collectionCount: favoriteCount,
        hiddenCount: lockedCount
      },
      collected: relationships.favorite,
      relationships,
      buckets,
      latest: latest.map((post) => publicPost(post, viewerId)),
      hot: hot.map((post) => publicPost(post, viewerId)),
      mine: mine.map((post) => publicPost(post, viewerId)),
      publicHistory: publicHistory.map((post) => publicPost(post, viewerId))
    };
  }

  async toggleCollection(userId: string, placeId: string, type: PlaceCollectionType = 'favorite') {
    const place = await this.prisma.place.findUnique({
      where: { id: placeId },
      select: { id: true }
    });
    if (!place) throw new NotFoundException('Place not found');
    const where = { userId_placeId_type: { userId, placeId, type } };
    const existing = await this.prisma.placeCollection.findUnique({ where });
    if (existing) {
      await this.prisma.placeCollection.delete({ where: { id: existing.id } });
      return { type, active: false, collected: false };
    }
    await this.prisma.placeCollection.create({
      data: { userId, placeId, type }
    });
    return { type, active: true, collected: true };
  }

  async createCustom(userId: string, dto: CreatePlaceDto) {
    const duplicate = await this.prisma.place.findFirst({
      where: {
        name: { equals: dto.name.trim(), mode: 'insensitive' },
        geohash: { startsWith: encodeGeohash(dto.latitude, dto.longitude, 7) }
      }
    });

    if (duplicate) return this.toPublicPlace(duplicate);

    const place = await this.prisma.place.create({
      data: {
        name: dto.name.trim(),
        type: dto.type ?? PlaceType.custom,
        country: '中国',
        province: dto.province,
        city: dto.city,
        district: dto.district,
        address: dto.address,
        latitude: dto.latitude,
        longitude: dto.longitude,
        geohash: encodeGeohash(dto.latitude, dto.longitude),
        parentPlaceId: dto.parentPlaceId,
        createdById: userId
      }
    });

    return this.toPublicPlace(place);
  }

  private toPublicPlace<T extends Place>(place: T) {
    if (!place.isSensitive) return place;

    return {
      ...place,
      latitude: null,
      longitude: null,
      address: null,
      locationPrecision: 'hidden'
    };
  }

  private timelineDateWhere(dto: PlaceTimelineDto): Prisma.PostWhereInput {
    const now = new Date();
    if (dto.year) {
      const year = Number(dto.year);
      if (Number.isFinite(year) && year > 1900 && year < 3000) {
        return {
          shotAt: {
            gte: new Date(Date.UTC(year, 0, 1)),
            lt: new Date(Date.UTC(year + 1, 0, 1))
          }
        };
      }
    }
    if (dto.range === 'all') return {};
    if (dto.range === 'today')
      return {
        shotAt: {
          gte: new Date(now.getFullYear(), now.getMonth(), now.getDate())
        }
      };
    if (dto.range === 'week')
      return {
        shotAt: { gte: new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000) }
      };
    if (dto.range === 'month')
      return {
        shotAt: { gte: new Date(now.getFullYear(), now.getMonth(), 1) }
      };
    return { shotAt: { gte: new Date(now.getFullYear(), 0, 1) } };
  }

  private visiblePostWhere(viewerId?: string): Prisma.PostWhereInput {
    if (!viewerId) return { visibility: PostVisibility.public };
    return {
      OR: [
        { visibility: PostVisibility.public },
        { userId: viewerId },
        {
          visibility: PostVisibility.friends,
          user: { followers: { some: { followerId: viewerId } } }
        },
        {
          visibility: PostVisibility.selected_friends,
          allowedViewers: { some: { userId: viewerId } }
        }
      ]
    };
  }

  private async timelineBuckets(placeId: string, visibleWhere: Prisma.PostWhereInput) {
    const now = new Date();
    const starts = {
      today: new Date(now.getFullYear(), now.getMonth(), now.getDate()),
      week: new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000),
      month: new Date(now.getFullYear(), now.getMonth(), 1),
      year: new Date(now.getFullYear(), 0, 1)
    };
    const [today, week, month, year, all, years] = await Promise.all([
      this.prisma.post.count({
        where: {
          placeId,
          status: PostStatus.published,
          shotAt: { gte: starts.today },
          AND: [visibleWhere]
        }
      }),
      this.prisma.post.count({
        where: {
          placeId,
          status: PostStatus.published,
          shotAt: { gte: starts.week },
          AND: [visibleWhere]
        }
      }),
      this.prisma.post.count({
        where: {
          placeId,
          status: PostStatus.published,
          shotAt: { gte: starts.month },
          AND: [visibleWhere]
        }
      }),
      this.prisma.post.count({
        where: {
          placeId,
          status: PostStatus.published,
          shotAt: { gte: starts.year },
          AND: [visibleWhere]
        }
      }),
      this.prisma.post.count({
        where: { placeId, status: PostStatus.published, AND: [visibleWhere] }
      }),
      this.prisma.post.findMany({
        where: {
          placeId,
          status: PostStatus.published,
          shotAt: { not: null },
          AND: [visibleWhere]
        },
        select: { shotAt: true },
        take: 500
      })
    ]);
    const yearCounts = years.reduce<Record<string, number>>((counts, post) => {
      if (!post.shotAt) return counts;
      const yearKey = String(post.shotAt.getFullYear());
      counts[yearKey] = (counts[yearKey] ?? 0) + 1;
      return counts;
    }, {});
    return {
      today,
      week,
      month,
      year,
      all,
      years: Object.entries(yearCounts)
        .map(([year, count]) => ({ year: Number(year), count }))
        .sort((left, right) => right.year - left.year)
    };
  }
}
