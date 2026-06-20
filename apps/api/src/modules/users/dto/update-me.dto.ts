import { MessagePrivacy, UserDefaultPrivacy } from '@prisma/client';
import { IsBoolean, IsEnum, IsOptional, IsString, MaxLength } from 'class-validator';

export class UpdateMeDto {
  @IsOptional()
  @IsString()
  @MaxLength(30)
  nickname?: string;

  @IsOptional()
  @IsString()
  @MaxLength(200)
  bio?: string;

  @IsOptional()
  @IsString()
  avatarUrl?: string;

  @IsOptional()
  @IsString()
  country?: string;

  @IsOptional()
  @IsString()
  city?: string;

  @IsOptional()
  @IsEnum(UserDefaultPrivacy)
  defaultPrivacy?: UserDefaultPrivacy;

  @IsOptional()
  @IsBoolean()
  allowNearbyDiscovery?: boolean;

  @IsOptional()
  @IsBoolean()
  preciseLocationWarning?: boolean;

  @IsOptional()
  @IsEnum(MessagePrivacy)
  messagePrivacy?: MessagePrivacy;

  @IsOptional()
  @IsBoolean()
  memoryReminders?: boolean;
}
