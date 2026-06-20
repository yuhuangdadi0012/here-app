import { FeedEventType } from '@prisma/client';
import { IsEnum, IsInt, IsObject, IsOptional, Max, Min } from 'class-validator';

export class FeedEventDto {
  @IsEnum(FeedEventType)
  eventType!: FeedEventType;

  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(3_600_000)
  durationMs?: number;

  @IsOptional()
  @IsObject()
  metadata?: Record<string, unknown>;
}
