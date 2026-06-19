import { PlaceType } from '@prisma/client';
import { IsEnum, IsLatitude, IsLongitude, IsOptional, IsString, IsUUID, Length } from 'class-validator';

export class CreatePlaceDto {
  @IsString()
  @Length(1, 80)
  name!: string;

  @IsOptional()
  @IsEnum(PlaceType)
  type: PlaceType = PlaceType.custom;

  @IsOptional()
  @IsString()
  @Length(1, 40)
  province?: string;

  @IsOptional()
  @IsString()
  @Length(1, 40)
  city?: string;

  @IsOptional()
  @IsString()
  @Length(1, 40)
  district?: string;

  @IsOptional()
  @IsString()
  @Length(1, 200)
  address?: string;

  @IsLatitude()
  latitude!: number;

  @IsLongitude()
  longitude!: number;

  @IsOptional()
  @IsUUID()
  parentPlaceId?: string;
}
