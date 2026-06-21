import { Body, Controller, Get, Param, ParseUUIDPipe, Post, UploadedFile, UseGuards, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { SafeUser } from '../users/users.service';
import { SendMessageDto } from './dto/send-message.dto';
import { MessagesService } from './messages.service';

@Controller('messages')
@UseGuards(JwtAuthGuard)
export class MessagesController {
  constructor(private readonly messagesService: MessagesService) {}

  @Get('conversations')
  conversations(@CurrentUser() user: SafeUser) {
    return this.messagesService.conversations(user.id);
  }

  @Post('direct/:userId')
  direct(
    @CurrentUser() user: SafeUser,
    @Param('userId', ParseUUIDPipe) targetUserId: string
  ) {
    return this.messagesService.directConversation(user.id, targetUserId);
  }

  @Get('conversations/:id')
  messages(
    @CurrentUser() user: SafeUser,
    @Param('id', ParseUUIDPipe) conversationId: string
  ) {
    return this.messagesService.messages(user.id, conversationId);
  }

  @Post('conversations/:id')
  send(
    @CurrentUser() user: SafeUser,
    @Param('id', ParseUUIDPipe) conversationId: string,
    @Body() dto: SendMessageDto
  ) {
    return this.messagesService.send(user.id, conversationId, dto);
  }

  @Post('conversations/:id/voice')
  @UseInterceptors(FileInterceptor('audio', { limits: { fileSize: 12 * 1024 * 1024 } }))
  sendVoice(
    @CurrentUser() user: SafeUser,
    @Param('id', ParseUUIDPipe) conversationId: string,
    @UploadedFile() file: Express.Multer.File,
    @Body('durationMs') durationMs: string
  ) {
    return this.messagesService.sendVoice(user.id, conversationId, file, Number(durationMs));
  }
}
