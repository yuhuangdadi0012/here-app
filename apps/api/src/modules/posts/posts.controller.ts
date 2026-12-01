import {
  Body,
  Controller,
  Delete,
  Get,
  Headers,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  Res,
  UploadedFile,
  UseGuards,
  UseInterceptors
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import type { Response } from 'express';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { OptionalJwtAuthGuard } from '../auth/guards/optional-jwt-auth.guard';
import { SafeUser } from '../users/users.service';
import { CreatePostDto } from './dto/create-post.dto';
import { CreateCommentDto } from './dto/create-comment.dto';
import { FeedEventDto } from './dto/feed-event.dto';
import { FeedQueryDto } from './dto/feed-query.dto';
import { MapClustersDto } from './dto/map-clusters.dto';
import { NearbyPostsDto } from './dto/nearby-posts.dto';
import { PlacePostsDto } from './dto/place-posts.dto';
import { UnlockPostDto } from './dto/unlock-post.dto';
import { UpdatePostPrivacyDto } from './dto/update-post-privacy.dto';
import { PostsService } from './posts.service';

@Controller('posts')
export class PostsController {
  constructor(private readonly postsService: PostsService) {}

  @Get('media/:id/:ticket/:file')
  media(
    @Param('id', ParseUUIDPipe) id: string,
    @Param('ticket') ticket: string,
    @Param('file') file: string,
    @Headers('range') range: string | undefined,
    @Res() response: Response
  ) {
    return this.postsService.serveMedia(id, ticket, file, range, response);
  }

  @Get('feed')
  @UseGuards(OptionalJwtAuthGuard)
  feed(@Query() query: FeedQueryDto, @CurrentUser() user?: SafeUser) {
    return this.postsService.publicFeed(query, user?.id);
  }

  @Get('nearby')
  @UseGuards(OptionalJwtAuthGuard)
  nearby(@Query() query: NearbyPostsDto, @CurrentUser() user?: SafeUser) {
    return this.postsService.nearby(query.latitude, query.longitude, query.radiusKm, query.timeRange, query.sort, user?.id);
  }

  @Get('map-clusters')
  @UseGuards(OptionalJwtAuthGuard)
  mapClusters(@Query() query: MapClustersDto, @CurrentUser() user?: SafeUser) {
    return this.postsService.mapClusters(query, user?.id);
  }

  @Get('place/:placeId')
  @UseGuards(OptionalJwtAuthGuard)
  placePosts(@Param('placeId', ParseUUIDPipe) placeId: string, @Query() query: PlacePostsDto, @CurrentUser() user?: SafeUser) {
    return this.postsService.placePosts(placeId, query, user?.id);
  }

  @Post(':id/unlock')
  @UseGuards(JwtAuthGuard)
  unlock(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string, @Body() dto: UnlockPostDto) {
    return this.postsService.unlock(user.id, id, dto.answer);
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
  @UseGuards(OptionalJwtAuthGuard)
  comments(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() user?: SafeUser) {
    return this.postsService.comments(id, user?.id);
  }

  @Post(':id/comments')
  @UseGuards(JwtAuthGuard)
  comment(
    @CurrentUser() user: SafeUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CreateCommentDto
  ) {
    return this.postsService.addComment(user.id, id, dto.text, dto.parentId);
  }

  @Post('comments/:id/like')
  @UseGuards(JwtAuthGuard)
  likeComment(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string) {
    return this.postsService.toggleCommentLike(user.id, id);
  }

  @Post(':id/share')
  @UseGuards(JwtAuthGuard)
  share(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string) {
    return this.postsService.registerShare(user.id, id);
  }

  @Post(':id/events')
  @UseGuards(JwtAuthGuard)
  event(
    @CurrentUser() user: SafeUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: FeedEventDto
  ) {
    return this.postsService.trackEvent(user.id, id, dto);
  }

  @Get('mine')
  @UseGuards(JwtAuthGuard)
  mine(@CurrentUser() user: SafeUser) {
    return this.postsService.mine(user.id);
  }

  @Post()
  @UseGuards(JwtAuthGuard)
  @UseInterceptors(FileInterceptor('media', { limits: { fileSize: 100 * 1024 * 1024 } }))
  create(
    @CurrentUser() user: SafeUser,
    @Body() dto: CreatePostDto,
    @UploadedFile() file?: Express.Multer.File
  ) {
    return this.postsService.create(user.id, dto, file);
  }

  @Patch(':id/privacy')
  @UseGuards(JwtAuthGuard)
  updatePrivacy(
    @CurrentUser() user: SafeUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdatePostPrivacyDto
  ) {
    return this.postsService.updatePrivacy(user.id, id, dto);
  }

  @Delete(':id')
  @UseGuards(JwtAuthGuard)
  delete(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string) {
    return this.postsService.delete(user.id, id);
  }
}
