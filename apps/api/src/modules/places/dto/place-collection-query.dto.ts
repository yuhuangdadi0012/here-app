import { IsIn, IsOptional } from 'class-validator';

export const placeCollectionTypes = ['favorite', 'want_to_go', 'visited'] as const;
export type PlaceCollectionType = (typeof placeCollectionTypes)[number];

export class PlaceCollectionQueryDto {
  @IsOptional()
  @IsIn(placeCollectionTypes)
  type: PlaceCollectionType = 'favorite';
}
