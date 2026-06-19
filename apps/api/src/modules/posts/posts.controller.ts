import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
  UploadedFile,
  UseGuards,
  UseInterceptors
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { SafeUser } from '../users/users.service';
import { CreatePostDto } from './dto/create-post.dto';
import { CreateCommentDto } from './dto/create-comment.dto';
import { NearbyPostsDto } from './dto/nearby-posts.dto';
import { PostsService } from './posts.service';

@Controller('posts')
export class PostsController {
  constructor(private readonly postsService: PostsService) {}

  @Get('feed')
  feed() {
    return this.postsService.publicFeed();
  }

  @Get('nearby')
  nearby(@Query() query: NearbyPostsDto) {
    return this.postsService.nearby(query.latitude, query.longitude, query.radiusKm);
  }

  @Get('following')
  @UseGuards(JwtAuthGuard)
  following(@CurrentUser() user: SafeUser) {
    return this.postsService.followingFeed(user.id);
  }

  @Post(':id/like')
  @UseGuards(JwtAuthGuard)
  like(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string) {
    return this.postsService.toggleLike(user.id, id);
  }

  @Get(':id/comments')
  comments(@Param('id', ParseUUIDPipe) id: string) {
    return this.postsService.comments(id);
  }

  @Post(':id/comments')
  @UseGuards(JwtAuthGuard)
  comment(
    @CurrentUser() user: SafeUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CreateCommentDto
  ) {
    return this.postsService.addComment(user.id, id, dto.text);
  }

  @Post(':id/share')
  @UseGuards(JwtAuthGuard)
  share(@Param('id', ParseUUIDPipe) id: string) {
    return this.postsService.registerShare(id);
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
