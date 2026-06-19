import { Transform } from 'class-transformer';
import { IsInt, IsOptional, IsString, Length, Max, Min } from 'class-validator';

export class SearchPlacesDto {
  @IsString()
  @Length(1, 80)
  query!: string;

  @IsOptional()
  @IsString()
  @Length(1, 40)
  city?: string;

  @IsOptional()
  @Transform(({ value }) => Number(value))
  @IsInt()
  @Min(1)
  @Max(50)
  limit = 20;
}
