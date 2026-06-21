import { Module } from '@nestjs/common';
import { UsersModule } from '../users/users.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { SafetyModule } from '../safety/safety.module';
import { MessagesController } from './messages.controller';
import { MessagesService } from './messages.service';
import { MediaModule } from '../media/media.module';

@Module({
  imports: [UsersModule, NotificationsModule, SafetyModule, MediaModule],
  controllers: [MessagesController],
  providers: [MessagesService]
})
export class MessagesModule {}
