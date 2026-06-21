import { IsDateString, IsIn, IsOptional, IsString, Length } from 'class-validator';

export class PlacePostsDto {
  @IsOptional()
  @IsString()
  @Length(1, 100)
  query?: string;

  @IsOptional()
  @IsIn(['newest', 'hot'])
  sort: 'newest' | 'hot' = 'newest';

  @IsOptional()
  @IsDateString()
  from?: string;

  @IsOptional()
  @IsDateString()
  to?: string;
}
