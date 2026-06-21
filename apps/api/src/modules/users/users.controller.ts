import { Body, Controller, Delete, Get, Param, ParseUUIDPipe, Patch, Post, UploadedFile, UseGuards, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { UpdateMeDto } from './dto/update-me.dto';
import { SafeUser, UsersService } from './users.service';

@Controller('users')
export class UsersController {
  constructor(private readonly usersService: UsersService) {}

  @Get('me')
  @UseGuards(JwtAuthGuard)
  getMe(@CurrentUser() user: SafeUser) {
    return user;
  }

  @Get('me/stats')
  @UseGuards(JwtAuthGuard)
  getMyStats(@CurrentUser() user: SafeUser) {
    return this.usersService.profileStats(user.id);
  }

  @Get('me/followers')
  @UseGuards(JwtAuthGuard)
  followers(@CurrentUser() user: SafeUser) {
    return this.usersService.socialList(user.id, 'followers');
  }

  @Get('me/following')
  @UseGuards(JwtAuthGuard)
  following(@CurrentUser() user: SafeUser) {
    return this.usersService.socialList(user.id, 'following');
  }

  @Get('me/mutuals')
  @UseGuards(JwtAuthGuard)
  mutuals(@CurrentUser() user: SafeUser) {
    return this.usersService.socialList(user.id, 'mutuals');
  }

  @Get(':id/profile')
  @UseGuards(JwtAuthGuard)
  profile(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string) {
    return this.usersService.publicProfile(user.id, id);
  }

  @Post(':id/follow')
  @UseGuards(JwtAuthGuard)
  follow(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string) {
    return this.usersService.toggleFollow(user.id, id);
  }

  @Patch('me')
  @UseGuards(JwtAuthGuard)
  async updateMe(@CurrentUser() user: SafeUser, @Body() dto: UpdateMeDto) {
    return this.usersService.updateProfile(user.id, dto);
  }

  @Post('me/avatar')
  @UseGuards(JwtAuthGuard)
  @UseInterceptors(FileInterceptor('avatar', { limits: { fileSize: 8 * 1024 * 1024 } }))
  updateAvatar(@CurrentUser() user: SafeUser, @UploadedFile() file?: Express.Multer.File) {
    return this.usersService.updateAvatar(user.id, file);
  }

  @Delete('me')
  @UseGuards(JwtAuthGuard)
  deleteMe(@CurrentUser() user: SafeUser) {
    return this.usersService.deleteAccount(user.id);
  }
}
