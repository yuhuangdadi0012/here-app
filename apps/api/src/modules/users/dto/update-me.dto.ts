import { MessagePrivacy, UserDefaultPrivacy } from '@prisma/client';
import { IsArray, IsBoolean, IsDateString, IsEnum, IsIn, IsOptional, IsString, MaxLength } from 'class-validator';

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
  @IsIn(['female', 'male', 'other', 'unspecified'])
  gender?: string;

  @IsOptional()
  @IsDateString()
  birthday?: string;

  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  interests?: string[];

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
