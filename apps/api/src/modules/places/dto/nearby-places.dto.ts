import { Transform } from 'class-transformer';
import { IsInt, IsLatitude, IsLongitude, IsNumber, IsOptional, Max, Min } from 'class-validator';

export class NearbyPlacesDto {
  @Transform(({ value }) => Number(value))
  @IsLatitude()
  latitude!: number;

  @Transform(({ value }) => Number(value))
  @IsLongitude()
  longitude!: number;

  @IsOptional()
  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(0.1)
  @Max(50)
  radiusKm = 5;

  @IsOptional()
  @Transform(({ value }) => Number(value))
  @IsInt()
  @Min(1)
  @Max(50)
  limit = 20;
}
