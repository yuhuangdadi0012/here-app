import { Body, Controller, Get, Param, ParseUUIDPipe, Post, Query, UseGuards } from '@nestjs/common';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { OptionalJwtAuthGuard } from '../auth/guards/optional-jwt-auth.guard';
import { SafeUser } from '../users/users.service';
import { CreatePlaceDto } from './dto/create-place.dto';
import { NearbyPlacesDto } from './dto/nearby-places.dto';
import { PlaceCollectionQueryDto } from './dto/place-collection-query.dto';
import { PlaceTimelineDto } from './dto/place-timeline.dto';
import { SearchPlacesDto } from './dto/search-places.dto';
import { PlacesService } from './places.service';

@Controller('places')
export class PlacesController {
  constructor(private readonly placesService: PlacesService) {}

  @Get('search')
  search(@Query() query: SearchPlacesDto) {
    return this.placesService.search(query);
  }

  @Get('nearby')
  nearby(@Query() query: NearbyPlacesDto) {
    return this.placesService.nearby(query);
  }

  @Get('me/library')
  @UseGuards(JwtAuthGuard)
  library(@CurrentUser() user: SafeUser) {
    return this.placesService.library(user.id);
  }

  @Get('me/memories')
  @UseGuards(JwtAuthGuard)
  memories(@CurrentUser() user: SafeUser) {
    return this.placesService.memories(user.id);
  }

  @Get(':id/timeline')
  @UseGuards(OptionalJwtAuthGuard)
  timeline(@Param('id', ParseUUIDPipe) id: string, @Query() query: PlaceTimelineDto, @CurrentUser() user?: SafeUser) {
    return this.placesService.timeline(id, query, user?.id);
  }

  @Post(':id/collection')
  @UseGuards(JwtAuthGuard)
  toggleCollection(@CurrentUser() user: SafeUser, @Param('id', ParseUUIDPipe) id: string, @Query() query: PlaceCollectionQueryDto) {
    return this.placesService.toggleCollection(user.id, id, query.type);
  }

  @Get(':id')
  getById(@Param('id', ParseUUIDPipe) id: string) {
    return this.placesService.getById(id);
  }

  @Post('custom')
  @UseGuards(JwtAuthGuard)
  createCustom(@CurrentUser() user: SafeUser, @Body() dto: CreatePlaceDto) {
    return this.placesService.createCustom(user.id, dto);
  }
}
