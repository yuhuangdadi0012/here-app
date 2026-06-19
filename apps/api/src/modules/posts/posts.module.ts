import { Module } from '@nestjs/common';
import { UsersModule } from '../users/users.module';
import { AdminPostsController } from './admin-posts.controller';
import { AdminGuard } from './admin.guard';
import { PostsController } from './posts.controller';
import { PostsService } from './posts.service';

@Module({
  imports: [UsersModule],
  controllers: [PostsController, AdminPostsController],
  providers: [PostsService, AdminGuard]
})
export class PostsModule {}
