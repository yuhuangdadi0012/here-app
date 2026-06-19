import { Injectable } from '@nestjs/common';
import {
  PostStatus,
  PostVisibility,
  Prisma,
  User,
  UserDefaultPrivacy
} from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { UpdateMeDto } from './dto/update-me.dto';

export type SafeUser = {
  id: string;
  email: string | null;
  phone: string | null;
  nickname: string;
  avatarUrl: string | null;
  bio: string | null;
  country: string | null;
  city: string | null;
  defaultPrivacy: UserDefaultPrivacy;
  status: string;
  createdAt: Date;
  updatedAt: Date;
};

@Injectable()
export class UsersService {
  constructor(private readonly prisma: PrismaService) {}

  findById(id: string) {
    return this.prisma.user.findUnique({
      where: { id }
    });
  }

  findByEmail(email: string) {
    return this.prisma.user.findUnique({
      where: { email }
    });
  }

  async createUser(input: {
    email: string;
    nickname: string;
    passwordHash: string;
  }) {
    return this.prisma.user.create({
      data: {
        email: input.email,
        nickname: input.nickname,
        passwordHash: input.passwordHash
      }
    });
  }

  async updateProfile(userId: string, dto: UpdateMeDto) {
    const updatedUser = await this.prisma.user.update({
      where: { id: userId },
      data: {
        nickname: dto.nickname,
        bio: dto.bio,
        avatarUrl: dto.avatarUrl,
        country: dto.country,
        city: dto.city,
        defaultPrivacy: dto.defaultPrivacy
      } satisfies Prisma.UserUpdateInput
    });

    return this.toSafeUser(updatedUser);
  }

  async profileStats(userId: string) {
    const [followers, followingRows, likes, posts] = await Promise.all([
      this.prisma.follow.count({ where: { followingId: userId } }),
      this.prisma.follow.findMany({
        where: { followerId: userId },
        select: { followingId: true }
      }),
      this.prisma.post.aggregate({
        where: {
          userId,
          status: PostStatus.published,
          visibility: PostVisibility.public
        },
        _sum: { likeCount: true }
      }),
      this.prisma.post.count({
        where: { userId, status: { not: PostStatus.deleted } }
      })
    ]);

    const followingIds = followingRows.map(({ followingId }) => followingId);
    const mutuals = followingIds.length
      ? await this.prisma.follow.count({
        where: {
          followerId: { in: followingIds },
          followingId: userId
        }
      })
      : 0;

    return {
      followers,
      following: followingIds.length,
      mutuals,
      likes: likes._sum.likeCount ?? 0,
      posts
    };
  }

  toSafeUser(user: User): SafeUser {
    return {
      id: user.id,
      email: user.email,
      phone: user.phone,
      nickname: user.nickname,
      avatarUrl: user.avatarUrl,
      bio: user.bio,
      country: user.country,
      city: user.city,
      defaultPrivacy: user.defaultPrivacy,
      status: user.status,
      createdAt: user.createdAt,
      updatedAt: user.updatedAt
    };
  }
}
