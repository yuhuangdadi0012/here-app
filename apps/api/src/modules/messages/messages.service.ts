import { ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { MediaStatus, PostStatus, PostVisibility } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { SendMessageDto } from './dto/send-message.dto';

const messageInclude = {
  sender: { select: { id: true, nickname: true, avatarUrl: true } },
  post: {
    include: {
      user: { select: { id: true, nickname: true, avatarUrl: true } },
      place: { select: { id: true, name: true, province: true, city: true, district: true } },
      mediaAssets: {
        where: { status: MediaStatus.ready },
        select: { id: true, mediaType: true, originalUrl: true, thumbnailUrl: true }
      }
    }
  }
} as const;

@Injectable()
export class MessagesService {
  constructor(private readonly prisma: PrismaService) {}

  async conversations(userId: string) {
    const memberships = await this.prisma.conversationMember.findMany({
      where: { userId },
      orderBy: { conversation: { updatedAt: 'desc' } },
      include: {
        conversation: {
          include: {
            members: {
              include: {
                user: { select: { id: true, nickname: true, avatarUrl: true, bio: true, city: true } }
              }
            },
            messages: { orderBy: { createdAt: 'desc' }, take: 1, include: messageInclude }
          }
        }
      }
    });

    const items = await Promise.all(memberships.map(async (membership) => ({
      id: membership.conversation.id,
      participants: membership.conversation.members
        .filter(({ userId: memberId }) => memberId !== userId)
        .map(({ user }) => user),
      lastMessage: membership.conversation.messages[0] ?? null,
      unreadCount: await this.prisma.message.count({
        where: {
          conversationId: membership.conversationId,
          senderId: { not: userId },
          createdAt: membership.lastReadAt ? { gt: membership.lastReadAt } : undefined
        }
      }),
      updatedAt: membership.conversation.updatedAt
    })));
    return { items };
  }

  async directConversation(userId: string, targetUserId: string) {
    if (userId === targetUserId) throw new ForbiddenException('Cannot message yourself');
    const target = await this.prisma.user.findUnique({ where: { id: targetUserId } });
    if (!target) throw new NotFoundException('User not found');
    const existing = await this.prisma.conversation.findFirst({
      where: {
        AND: [
          { members: { some: { userId } } },
          { members: { some: { userId: targetUserId } } },
          { members: { every: { userId: { in: [userId, targetUserId] } } } }
        ]
      }
    });
    if (existing) return existing;
    return this.prisma.conversation.create({
      data: {
        members: { create: [{ userId }, { userId: targetUserId }] }
      }
    });
  }

  async messages(userId: string, conversationId: string) {
    await this.requireMembership(userId, conversationId);
    const items = await this.prisma.message.findMany({
      where: { conversationId },
      orderBy: { createdAt: 'asc' },
      take: 300,
      include: messageInclude
    });
    await this.prisma.conversationMember.update({
      where: { conversationId_userId: { conversationId, userId } },
      data: { lastReadAt: new Date() }
    });
    return { items };
  }

  async send(userId: string, conversationId: string, dto: SendMessageDto) {
    await this.requireMembership(userId, conversationId);
    if (dto.postId) {
      const post = await this.prisma.post.findFirst({
        where: {
          id: dto.postId,
          status: PostStatus.published,
          visibility: PostVisibility.public
        }
      });
      if (!post) throw new NotFoundException('Post not found');
    }
    return this.prisma.$transaction(async (transaction) => {
      const message = await transaction.message.create({
        data: {
          conversationId,
          senderId: userId,
          text: dto.text?.trim() || null,
          postId: dto.postId
        },
        include: messageInclude
      });
      await transaction.conversation.update({
        where: { id: conversationId },
        data: { updatedAt: new Date() }
      });
      if (dto.postId) {
        await transaction.post.update({
          where: { id: dto.postId },
          data: { shareCount: { increment: 1 } }
        });
      }
      return message;
    });
  }

  private async requireMembership(userId: string, conversationId: string) {
    const membership = await this.prisma.conversationMember.findUnique({
      where: { conversationId_userId: { conversationId, userId } }
    });
    if (!membership) throw new ForbiddenException('Conversation access required');
    return membership;
  }
}
