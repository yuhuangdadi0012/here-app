import { Module } from '@nestjs/common';
import { MediaProcessingService } from './media-processing.service';
import { MediaStorageService } from './media-storage.service';

@Module({
  providers: [MediaStorageService, MediaProcessingService],
  exports: [MediaStorageService, MediaProcessingService]
})
export class MediaModule {}
