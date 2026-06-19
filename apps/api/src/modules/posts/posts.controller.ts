import {
  Body,
  Controller,
  Get,
  Post,
  UploadedFile,
  UseGuards,
  UseInterceptors
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { SafeUser } from '../users/users.service';
import { CreatePostDto } from './dto/create-post.dto';
import { PostsService } from './posts.service';

@Controller('posts')
export class PostsController {
  constructor(private readonly postsService: PostsService) {}

  @Get('feed')
  feed() {
    return this.postsService.publicFeed();
  }

  @Get('mine')
  @UseGuards(JwtAuthGuard)
  mine(@CurrentUser() user: SafeUser) {
    return this.postsService.mine(user.id);
  }

  @Post()
  @UseGuards(JwtAuthGuard)
  @UseInterceptors(FileInterceptor('media', { limits: { fileSize: 15 * 1024 * 1024 } }))
  create(
    @CurrentUser() user: SafeUser,
    @Body() dto: CreatePostDto,
    @UploadedFile() file?: Express.Multer.File
  ) {
    return this.postsService.create(user.id, dto, file);
  }
}
