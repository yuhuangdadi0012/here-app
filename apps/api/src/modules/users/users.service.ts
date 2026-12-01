import { BadRequestException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import {
  MessagePrivacy,
  NotificationType,
  PostStatus,
  PostVisibility,
  Prisma,
  User,
  UserDefaultPrivacy
} from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationsService } from '../notifications/notifications.service';
import { UpdateMeDto } from './dto/update-me.dto';
import { randomInt } from 'node:crypto';
import { MediaStorageService } from '../media/media-storage.service';
import { publicPost } from '../posts/public-post';

export type SafeUser = {
  id: string;
  hereId: string | null;
  email: string | null;
  phone: string | null;
  nickname: string;
  avatarUrl: string | null;
  bio: string | null;
  country: string | null;
  city: string | null;
  gender: string | null;
  birthday: Date | null;
  interests: string[];
  defaultPrivacy: UserDefaultPrivacy;
  allowNearbyDiscovery: boolean;
  preciseLocationWarning: boolean;
  messagePrivacy: MessagePrivacy;
  memoryReminders: boolean;
  status: string;
  createdAt: Date;
  updatedAt: Date;
};

@Injectable()
export class UsersService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly notifications: NotificationsService,
    private readonly storage: MediaStorageService
  ) {}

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
        hereId: await this.nextHereId(),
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
        gender: dto.gender,
        birthday: dto.birthday ? new Date(dto.birthday) : undefined,
        interests: dto.interests ? dto.interests.slice(0, 12) : undefined,
        country: dto.country,
        city: dto.city,
        defaultPrivacy: dto.defaultPrivacy,
        allowNearbyDiscovery: dto.allowNearbyDiscovery,
        preciseLocationWarning: dto.preciseLocationWarning,
        messagePrivacy: dto.messagePrivacy,
        memoryReminders: dto.memoryReminders
      } satisfies Prisma.UserUpdateInput
    });

    return this.toSafeUser(updatedUser);
  }

  async updateAvatar(userId: string, file?: Express.Multer.File) {
    if (!file || !['image/jpeg', 'image/png', 'image/webp'].includes(file.mimetype)) {
      throw new BadRequestException('A JPEG, PNG or WebP avatar is required');
    }
    const extension = file.mimetype === 'image/png' ? 'png' : file.mimetype === 'image/webp' ? 'webp' : 'jpg';
    const stored = await this.storage.storeBuffer(`avatars/${userId}/${Date.now()}.${extension}`, file.buffer, file.mimetype);
    const user = await this.prisma.user.update({ where: { id: userId }, data: { avatarUrl: stored.url } });
    return this.toSafeUser(user);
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

  async socialList(userId: string, kind: 'followers' | 'following' | 'mutuals') {
    const [followerRows, followingRows, blockRows] = await Promise.all([
      this.prisma.follow.findMany({ where: { followingId: userId }, select: { followerId: true } }),
      this.prisma.follow.findMany({ where: { followerId: userId }, select: { followingId: true } }),
      this.prisma.block.findMany({
        where: { OR: [{ blockerId: userId }, { blockedId: userId }] },
        select: { blockerId: true, blockedId: true }
      })
    ]);
    const blockedIds = new Set(blockRows.map((row) => row.blockerId === userId ? row.blockedId : row.blockerId));
    const followerIds = new Set(followerRows.map(({ followerId }) => followerId));
    const followingIds = new Set(followingRows.map(({ followingId }) => followingId));
    const ids = kind === 'followers'
      ? [...followerIds]
      : kind === 'following'
        ? [...followingIds]
        : [...followingIds].filter((id) => followerIds.has(id));
    const users = await this.prisma.user.findMany({
      where: { id: { in: ids.filter((id) => !blockedIds.has(id)) }, status: 'active' },
      select: { id: true, nickname: true, avatarUrl: true, bio: true, city: true }
    });
    return {
      items: users.map((user) => ({
        ...user,
        isFollowing: followingIds.has(user.id),
        followsYou: followerIds.has(user.id)
      }))
    };
  }

  async toggleFollow(userId: string, targetUserId: string) {
    if (userId === targetUserId) throw new BadRequestException('Cannot follow yourself');
    const target = await this.prisma.user.findUnique({ where: { id: targetUserId } });
    if (!target) throw new NotFoundException('User not found');
    const blocked = await this.prisma.block.findFirst({
      where: {
        OR: [
          { blockerId: userId, blockedId: targetUserId },
          { blockerId: targetUserId, blockedId: userId }
        ]
      }
    });
    if (blocked) throw new ForbiddenException('Follow unavailable');
    const existing = await this.prisma.follow.findUnique({
      where: { followerId_followingId: { followerId: userId, followingId: targetUserId } }
    });
    if (existing) {
      await this.prisma.follow.delete({ where: { id: existing.id } });
      return { following: false };
    }
    await this.prisma.follow.create({ data: { followerId: userId, followingId: targetUserId } });
    await this.notifications.create({
      recipientId: targetUserId,
      actorId: userId,
      type: NotificationType.follow,
      title: '新粉丝',
      body: '有人通过地点与回忆关注了你'
    });
    return { following: true };
  }

  async publicProfile(viewerId: string, targetUserId: string) {
    const blocked = await this.prisma.block.findFirst({
      where: {
        OR: [
          { blockerId: viewerId, blockedId: targetUserId },
          { blockerId: targetUserId, blockedId: viewerId }
        ]
      }
    });
    if (blocked) throw new ForbiddenException('Profile unavailable');
    const user = await this.prisma.user.findUnique({
      where: { id: targetUserId },
      select: { id: true, hereId: true, nickname: true, avatarUrl: true, bio: true, city: true, country: true, gender: true, birthday: true, interests: true }
    });
    if (!user) throw new NotFoundException('User not found');
    const [stats, relation, posts] = await Promise.all([
      this.profileStats(targetUserId),
      this.prisma.follow.findUnique({
        where: { followerId_followingId: { followerId: viewerId, followingId: targetUserId } }
      }),
      this.prisma.post.findMany({
        where: {
          userId: targetUserId,
          status: PostStatus.published,
          visibility: PostVisibility.public,
          isSensitiveLocation: false
        },
        orderBy: { publishedAt: 'desc' },
        take: 100,
        include: {
          user: { select: { id: true, nickname: true, avatarUrl: true } },
          place: { select: { id: true, name: true, province: true, city: true, district: true } },
          mediaAssets: {
            where: { status: 'ready' },
            select: { id: true, mediaType: true, originalUrl: true, thumbnailUrl: true }
          }
        }
      })
    ]);
    return { user, stats, isFollowing: Boolean(relation), posts: posts.map((post) => publicPost(post, viewerId)) };
  }

  async deleteAccount(userId: string) {
    await this.prisma.$transaction([
      this.prisma.post.updateMany({ where: { userId }, data: { status: PostStatus.deleted } }),
      this.prisma.follow.deleteMany({ where: { OR: [{ followerId: userId }, { followingId: userId }] } }),
      this.prisma.user.update({
        where: { id: userId },
        data: {
          email: `deleted-${userId}@here.invalid`,
          phone: null,
          nickname: '已注销用户',
          avatarUrl: null,
          bio: null,
          city: null,
          country: null,
          passwordHash: null,
          status: 'deleted'
        }
      })
    ]);
    return { deleted: true };
  }

  toSafeUser(user: User): SafeUser {
    return {
      id: user.id,
      hereId: user.hereId,
      email: user.email,
      phone: user.phone,
      nickname: user.nickname,
      avatarUrl: user.avatarUrl,
      bio: user.bio,
      country: user.country,
      city: user.city,
      gender: user.gender,
      birthday: user.birthday,
      interests: user.interests,
      defaultPrivacy: user.defaultPrivacy,
      allowNearbyDiscovery: user.allowNearbyDiscovery,
      preciseLocationWarning: user.preciseLocationWarning,
      messagePrivacy: user.messagePrivacy,
      memoryReminders: user.memoryReminders,
      status: user.status,
      createdAt: user.createdAt,
      updatedAt: user.updatedAt
    };
  }

  private async nextHereId() {
    for (let attempt = 0; attempt < 10; attempt += 1) {
      const hereId = String(randomInt(10_000_000, 99_999_999));
      if (!await this.prisma.user.findUnique({ where: { hereId } })) return hereId;
    }
    throw new BadRequestException('Unable to allocate Here ID');
  }
}
