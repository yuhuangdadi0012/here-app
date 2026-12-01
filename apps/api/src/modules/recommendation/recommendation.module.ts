import { Module } from '@nestjs/common';
import { SafetyModule } from '../safety/safety.module';
import { RecommendationService } from './recommendation.service';

@Module({
  imports: [SafetyModule],
  providers: [RecommendationService],
  exports: [RecommendationService]
})
export class RecommendationModule {}
