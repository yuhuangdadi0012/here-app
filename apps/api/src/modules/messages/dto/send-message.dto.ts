import { MessageType } from '@prisma/client';
import { IsEnum, IsOptional, IsString, IsUUID, MaxLength, ValidateIf } from 'class-validator';

export class SendMessageDto {
  @IsOptional()
  @IsString()
  @MaxLength(2000)
  text?: string;

  @IsOptional()
  @IsUUID()
  postId?: string;

  @IsOptional()
  @IsEnum(MessageType)
  messageType?: MessageType;

  @ValidateIf((value) => !value.text && !value.postId)
  @IsString()
  contentRequired?: string;
}
