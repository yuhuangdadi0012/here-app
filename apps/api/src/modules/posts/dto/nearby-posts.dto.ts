import { Transform } from 'class-transformer';
import { IsIn, IsNumber, IsOptional, Max, Min } from 'class-validator';

export class NearbyPostsDto {
  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(-90)
  @Max(90)
  latitude!: number;

  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(-180)
  @Max(180)
  longitude!: number;

  @IsOptional()
  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(0.1)
  @Max(5000)
  radiusKm = 100;

  @IsOptional()
  @IsIn(['moment', 'today', 'week', 'month', 'all'])
  timeRange: 'moment' | 'today' | 'week' | 'month' | 'all' = 'all';

  @IsOptional()
  @IsIn(['latest', 'hot', 'history'])
  sort: 'latest' | 'hot' | 'history' = 'hot';
}
