import { PostType, PostVisibility } from '@prisma/client';
import { IsDateString, IsEnum, IsOptional, IsString, IsUUID, Length } from 'class-validator';

export class CreatePostDto {
  @IsOptional()
  @IsEnum(PostType)
  type: PostType = PostType.photo;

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

  @IsUUID()
  placeId!: string;

  @IsOptional()
  @IsDateString()
  shotAt?: string;
}
