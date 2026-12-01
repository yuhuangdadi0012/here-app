import { Injectable } from '@nestjs/common';
import { NotificationType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class NotificationsService {
  constructor(private readonly prisma: PrismaService) {}

  create(input: {
    recipientId: string;
    actorId?: string;
    postId?: string;
    type: NotificationType;
    title: string;
    body: string;
  }) {
    if (input.recipientId === input.actorId) return Promise.resolve(null);
    return this.prisma.notification.create({ data: input });
  }

  async list(userId: string) {
    const items = await this.prisma.notification.findMany({
      where: { recipientId: userId },
      orderBy: { createdAt: 'desc' },
      take: 100,
      include: {
        actor: { select: { id: true, nickname: true, avatarUrl: true } },
        post: {
          select: {
            id: true,
            type: true,
            userId: true,
            status: true,
            visibility: true,
            description: true,
            mediaAssets: {
              where: { status: 'ready' },
              take: 1,
              select: { id: true, mediaType: true, originalUrl: true, thumbnailUrl: true }
            }
          }
        }
      }
    });
    return {
      items: items.map((item) => ({
        ...item,
        post: item.post && item.post.status !== 'deleted' &&
          (item.post.userId === userId || (item.post.status === 'published' && item.post.visibility === 'public'))
          ? item.post : null
      })),
      unreadCount: items.filter(({ isRead }) => !isRead).length
    };
  }

  async markAllRead(userId: string) {
    const result = await this.prisma.notification.updateMany({
      where: { recipientId: userId, isRead: false },
      data: { isRead: true }
    });
    return { updated: result.count };
  }
}
