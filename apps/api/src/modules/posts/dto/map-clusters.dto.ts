import { Transform } from 'class-transformer';
import { IsIn, IsNumber, IsOptional, Max, Min } from 'class-validator';

export class MapClustersDto {
  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(-90)
  @Max(90)
  north!: number;

  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(-90)
  @Max(90)
  south!: number;

  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(-180)
  @Max(180)
  east!: number;

  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(-180)
  @Max(180)
  west!: number;

  @IsOptional()
  @Transform(({ value }) => Number(value))
  @IsNumber()
  @Min(1)
  @Max(20)
  zoom = 8;

  @IsOptional()
  @IsIn(['moment', 'today', 'week', 'month', 'all'])
  timeRange: 'moment' | 'today' | 'week' | 'month' | 'all' = 'all';

  @IsOptional()
  @IsIn(['latest', 'hot', 'history'])
  sort: 'latest' | 'hot' | 'history' = 'hot';

  @IsOptional()
  @IsIn(['image', 'video', 'all'])
  mediaType: 'image' | 'video' | 'all' = 'all';

  @IsOptional()
  @IsIn(['travel', 'daily', 'school', 'company', 'restaurant', 'scenic', 'activity', 'other', 'all'])
  contentType: 'travel' | 'daily' | 'school' | 'company' | 'restaurant' | 'scenic' | 'activity' | 'other' | 'all' = 'all';
}
