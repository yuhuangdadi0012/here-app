import { IsIn, IsOptional } from 'class-validator';

export class PlaceTimelineDto {
  @IsOptional()
  @IsIn(['today', 'week', 'month', 'year', 'all'])
  range: 'today' | 'week' | 'month' | 'year' | 'all' = 'all';

  @IsOptional()
  year?: string;
}
