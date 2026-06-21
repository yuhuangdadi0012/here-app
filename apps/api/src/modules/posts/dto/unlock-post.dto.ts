import { IsString, Length } from 'class-validator';

export class UnlockPostDto {
  @IsString()
  @Length(1, 120)
  answer!: string;
}
