import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { ReportTargetType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateReportDto } from './dto/create-report.dto';

@Injectable()
export class SafetyService {
  constructor(private readonly prisma: PrismaService) {}

  async report(reporterId: string, dto: CreateReportDto) {
    const exists = await this.targetExists(dto.targetType, dto.targetId);
    if (!exists) throw new NotFoundException('Report target not found');
    return this.prisma.report.create({
      data: {
        reporterId,
        targetType: dto.targetType,
        targetId: dto.targetId,
        reason: dto.reason.trim(),
        details: dto.details?.trim()
      }
    });
  }

  async toggleBlock(blockerId: string, blockedId: string) {
    if (blockerId === blockedId) throw new BadRequestException('Cannot block yourself');
    const target = await this.prisma.user.findFirst({ where: { id: blockedId, status: 'active' } });
    if (!target) throw new NotFoundException('User not found');
    const existing = await this.prisma.block.findUnique({
      where: { blockerId_blockedId: { blockerId, blockedId } }
    });
    if (existing) {
      await this.prisma.block.delete({ where: { id: existing.id } });
      return { blocked: false };
    }
    await this.prisma.$transaction([
      this.prisma.block.create({ data: { blockerId, blockedId } }),
      this.prisma.follow.deleteMany({
        where: {
          OR: [
            { followerId: blockerId, followingId: blockedId },
            { followerId: blockedId, followingId: blockerId }
          ]
        }
      })
    ]);
    return { blocked: true };
  }

  async blocks(userId: string) {
    const rows = await this.prisma.block.findMany({
      where: { blockerId: userId },
      orderBy: { createdAt: 'desc' },
      include: { blocked: { select: { id: true, nickname: true, avatarUrl: true, bio: true, city: true } } }
    });
    return { items: rows.map(({ blocked }) => blocked) };
  }

  async blockedIds(userId: string) {
    const rows = await this.prisma.block.findMany({
      where: { OR: [{ blockerId: userId }, { blockedId: userId }] },
      select: { blockerId: true, blockedId: true }
    });
    return rows.map((row) => row.blockerId === userId ? row.blockedId : row.blockerId);
  }

  async isBlockedEither(leftId: string, rightId: string) {
    return Boolean(await this.prisma.block.findFirst({
      where: {
        OR: [
          { blockerId: leftId, blockedId: rightId },
          { blockerId: rightId, blockedId: leftId }
        ]
      }
    }));
  }

  private targetExists(type: ReportTargetType, id: string) {
    switch (type) {
    case ReportTargetType.post: return this.prisma.post.findUnique({ where: { id } });
    case ReportTargetType.user: return this.prisma.user.findUnique({ where: { id } });
    case ReportTargetType.comment: return this.prisma.comment.findUnique({ where: { id } });
    case ReportTargetType.place: return this.prisma.place.findUnique({ where: { id } });
    }
  }
}
