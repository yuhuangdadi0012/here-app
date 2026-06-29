import { LocationVisibilityMode, PostVisibility } from '@prisma/client';
import { Transform } from 'class-transformer';
import { IsArray, IsEnum, IsOptional, IsString, IsUUID, Length } from 'class-validator';

export class UpdatePostPrivacyDto {
  @IsEnum(PostVisibility)
  visibility!: PostVisibility;

  @IsOptional()
  @IsEnum(LocationVisibilityMode)
  locationVisibilityMode?: LocationVisibilityMode;

  @IsOptional()
  @IsString()
  @Length(2, 120)
  accessQuestion?: string;

  @IsOptional()
  @IsString()
  @Length(1, 120)
  accessAnswer?: string;

  @IsOptional()
  @Transform(({ value }) => {
    if (Array.isArray(value)) return value;
    try { return JSON.parse(value); } catch { return []; }
  })
  @IsArray()
  @IsUUID('4', { each: true })
  selectedViewerIds?: string[];
}
