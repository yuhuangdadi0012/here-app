import { ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { MediaStatus, MessagePrivacy, MessageType, NotificationType, PostStatus, PostVisibility } from '@prisma/client';
import { NotificationsService } from '../notifications/notifications.service';
import { PrismaService } from '../prisma/prisma.service';
import { RealtimeHub } from '../realtime/realtime.service';
import { SafetyService } from '../safety/safety.service';
import { SendMessageDto } from './dto/send-message.dto';
import { MediaStorageService } from '../media/media-storage.service';
import { BadRequestException } from '@nestjs/common';
import { publicPost } from '../posts/public-post';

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

function safeMessage<T extends { post: Parameters<typeof publicPost>[0] & {
  status: PostStatus; visibility: PostVisibility;
} | null }>(message: T) {
  const post = message.post;
  return {
    ...message,
    post: post?.status === PostStatus.published && post.visibility === PostVisibility.public
      ? publicPost(post)
      : null
  };
}

@Injectable()
export class MessagesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly notifications: NotificationsService,
    private readonly safety: SafetyService,
    private readonly realtime: RealtimeHub,
    private readonly storage: MediaStorageService
  ) {}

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
      lastMessage: membership.conversation.messages[0] ? safeMessage(membership.conversation.messages[0]) : null,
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
    if (await this.safety.isBlockedEither(userId, targetUserId)) {
      throw new ForbiddenException('Messaging unavailable');
    }
    if (!await this.canMessage(userId, targetUserId, target.messagePrivacy)) {
      throw new ForbiddenException('This user only accepts messages from permitted people');
    }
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
    return { items: items.map(safeMessage) };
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
    const message = await this.prisma.$transaction(async (transaction) => {
      const message = await transaction.message.create({
        data: {
          conversationId,
          senderId: userId,
          text: dto.text?.trim() || null,
          postId: dto.postId,
          messageType: dto.postId ? MessageType.post : (dto.messageType ?? MessageType.text)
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
    const members = await this.prisma.conversationMember.findMany({
      where: { conversationId },
      select: { userId: true }
    });
    const recipients = members.map(({ userId: memberId }) => memberId).filter((memberId) => memberId !== userId);
    await Promise.all(recipients.map((recipientId) => this.notifications.create({
      recipientId,
      actorId: userId,
      postId: dto.postId,
      type: NotificationType.message,
      title: '收到新消息',
      body: dto.text?.trim() || '分享了一段地点回忆'
    })));
    this.realtime.broadcast(recipients, { type: 'message', conversationId });
    return safeMessage(message);
  }

  async sendVoice(userId: string, conversationId: string, file?: Express.Multer.File, durationMs = 0) {
    await this.requireMembership(userId, conversationId);
    if (!file || !['audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac'].includes(file.mimetype)) {
      throw new BadRequestException('An M4A or AAC voice message is required');
    }
    if (!Number.isFinite(durationMs) || durationMs < 300 || durationMs > 120_000) {
      throw new BadRequestException('Voice duration must be between 0.3 and 120 seconds');
    }
    const stored = await this.storage.storeBuffer(`messages/${conversationId}/${Date.now()}.m4a`, file.buffer, 'audio/mp4');
    const message = await this.prisma.message.create({
      data: {
        conversationId,
        senderId: userId,
        messageType: MessageType.voice,
        audioUrl: stored.url,
        audioDurationMs: Math.round(durationMs)
      },
      include: messageInclude
    });
    await this.prisma.conversation.update({ where: { id: conversationId }, data: { updatedAt: new Date() } });
    const members = await this.prisma.conversationMember.findMany({ where: { conversationId }, select: { userId: true } });
    const recipients = members.map(({ userId: id }) => id).filter((id) => id !== userId);
    await Promise.all(recipients.map((recipientId) => this.notifications.create({
      recipientId, actorId: userId, type: NotificationType.message, title: '收到语音消息', body: '[语音]'
    })));
    this.realtime.broadcast(recipients, { type: 'message', conversationId, message });
    return message;
  }

  private async requireMembership(userId: string, conversationId: string) {
    const membership = await this.prisma.conversationMember.findUnique({
      where: { conversationId_userId: { conversationId, userId } }
    });
    if (!membership) throw new ForbiddenException('Conversation access required');
    return membership;
  }

  private async canMessage(senderId: string, recipientId: string, privacy: MessagePrivacy) {
    if (privacy === MessagePrivacy.everyone) return true;
    if (privacy === MessagePrivacy.nobody) return false;
    const recipientFollowsSender = await this.prisma.follow.findUnique({
      where: { followerId_followingId: { followerId: recipientId, followingId: senderId } }
    });
    if (privacy === MessagePrivacy.following) return Boolean(recipientFollowsSender);
    const senderFollowsRecipient = await this.prisma.follow.findUnique({
      where: { followerId_followingId: { followerId: senderId, followingId: recipientId } }
    });
    return Boolean(recipientFollowsSender && senderFollowsRecipient);
  }
}
