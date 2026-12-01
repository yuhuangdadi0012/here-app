import { Module } from '@nestjs/common';
import { UsersModule } from '../users/users.module';
import { SafetyModule } from '../safety/safety.module';
import { PlacesController } from './places.controller';
import { PlacesService } from './places.service';

@Module({
  imports: [UsersModule, SafetyModule],
  controllers: [PlacesController],
  providers: [PlacesService]
})
export class PlacesModule {}
