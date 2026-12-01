import { Module } from '@nestjs/common';
import { OptionalJwtAuthGuard } from '../auth/guards/optional-jwt-auth.guard';
import { UsersModule } from '../users/users.module';
import { MediaModule } from '../media/media.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { RecommendationModule } from '../recommendation/recommendation.module';
import { SafetyModule } from '../safety/safety.module';
import { AdminPostsController } from './admin-posts.controller';
import { AdminGuard } from './admin.guard';
import { PostsController } from './posts.controller';
import { PostsService } from './posts.service';

@Module({
  imports: [UsersModule, MediaModule, NotificationsModule, SafetyModule, RecommendationModule],
  controllers: [PostsController, AdminPostsController],
  providers: [PostsService, AdminGuard, OptionalJwtAuthGuard]
})
export class PostsModule {}
