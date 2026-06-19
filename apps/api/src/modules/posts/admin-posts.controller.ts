import { Controller, Get, Param, ParseUUIDPipe, Post, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AdminGuard } from './admin.guard';
import { PostsService } from './posts.service';

@Controller('admin/posts')
@UseGuards(JwtAuthGuard, AdminGuard)
export class AdminPostsController {
  constructor(private readonly postsService: PostsService) {}

  @Get('pending')
  pending() {
    return this.postsService.pendingReview();
  }

  @Post(':id/approve')
  approve(@Param('id', ParseUUIDPipe) id: string) {
    return this.postsService.moderate(id, 'approve');
  }

  @Post(':id/reject')
  reject(@Param('id', ParseUUIDPipe) id: string) {
    return this.postsService.moderate(id, 'reject');
  }
}
