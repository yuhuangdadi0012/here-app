import { LocationVisibilityMode, PostContentType, PostType, PostVisibility } from '@prisma/client';
import { Transform } from 'class-transformer';
import { IsArray, IsDateString, IsEnum, IsOptional, IsString, IsUUID, Length } from 'class-validator';

export class CreatePostDto {
  @IsOptional()
  @IsUUID('4')
  publishRequestId?: string;

  @IsOptional()
  @IsEnum(PostType)
  type: PostType = PostType.photo;

  @IsOptional()
  @IsEnum(PostContentType)
  contentType: PostContentType = PostContentType.daily;

  @IsOptional()
  @IsString()
  @Length(1, 100)
  title?: string;

  @IsOptional()
  @IsString()
  @Length(1, 2000)
  description?: string;

  @IsOptional()
  @IsEnum(PostVisibility)
  visibility: PostVisibility = PostVisibility.private;

  @IsOptional()
  @IsEnum(LocationVisibilityMode)
  locationVisibilityMode: LocationVisibilityMode = LocationVisibilityMode.precise;

  @IsUUID()
  placeId!: string;

  @IsOptional()
  @IsDateString()
  shotAt?: string;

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
