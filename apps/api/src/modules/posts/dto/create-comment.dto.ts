import { IsOptional, IsString, IsUUID, Length } from 'class-validator';

export class CreateCommentDto {
  @IsString()
  @Length(1, 500)
  text!: string;

  @IsOptional()
  @IsUUID()
  parentId?: string;
}
