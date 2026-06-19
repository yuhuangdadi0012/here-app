import { ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { Place, PlaceType, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreatePlaceDto } from './dto/create-place.dto';
import { NearbyPlacesDto } from './dto/nearby-places.dto';
import { SearchPlacesDto } from './dto/search-places.dto';
import { encodeGeohash } from './geohash';

type NearbyRow = Place & { distanceMeters: number };

@Injectable()
export class PlacesService {
  constructor(private readonly prisma: PrismaService) {}

  async search(dto: SearchPlacesDto) {
    const places = await this.prisma.place.findMany({
      where: {
        name: { contains: dto.query, mode: 'insensitive' },
        city: dto.city ? { equals: dto.city, mode: 'insensitive' } : undefined
      },
      orderBy: [{ popularityScore: 'desc' }, { name: 'asc' }],
      take: dto.limit,
      include: { _count: { select: { posts: true } } }
    });

    return { items: places.map((place) => this.toPublicPlace(place)) };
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
        _count: { select: { posts: true, childPlaces: true } }
      }
    });

    if (!place) throw new NotFoundException('Place not found');
    return this.toPublicPlace(place);
  }

  async createCustom(userId: string, dto: CreatePlaceDto) {
    const duplicate = await this.prisma.place.findFirst({
      where: {
        name: { equals: dto.name.trim(), mode: 'insensitive' },
        geohash: { startsWith: encodeGeohash(dto.latitude, dto.longitude, 7) }
      }
    });

    if (duplicate) throw new ConflictException('A nearby place with this name already exists');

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
}
