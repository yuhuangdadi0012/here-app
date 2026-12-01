import { Injectable, Logger, OnModuleDestroy } from '@nestjs/common';
import { MediaStatus } from '@prisma/client';
import { Queue, Worker } from 'bullmq';
import { randomUUID } from 'node:crypto';
import { execFile } from 'node:child_process';
import { mkdir, readdir, rm, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { promisify } from 'node:util';
import { PrismaService } from '../prisma/prisma.service';
import { MediaStorageService } from './media-storage.service';

const execFileAsync = promisify(execFile);
type MediaJob = { assetId: string; originalUrl: string };

@Injectable()
export class MediaProcessingService implements OnModuleDestroy {
  private readonly logger = new Logger(MediaProcessingService.name);
  private readonly queue?: Queue<MediaJob>;
  private readonly worker?: Worker<MediaJob>;
  private readonly localJobs = new Set<string>();

  constructor(
    private readonly prisma: PrismaService,
    private readonly storage: MediaStorageService
  ) {
    const connection = this.redisConnection();
    if (connection) {
      this.queue = new Queue<MediaJob>('here-media', {
        connection: { ...connection, enableOfflineQueue: false, maxRetriesPerRequest: 1 }
      });
      this.worker = new Worker<MediaJob>('here-media', (job) => this.process(job.data), {
        connection,
        concurrency: 1
      });
      this.worker.on('failed', (job, error) => this.logger.error(`Media job ${job?.id} failed`, error));
    }
  }

  async enqueue(job: MediaJob) {
    if (this.queue) {
      await this.queue.add('transcode', job, {
        jobId: job.assetId,
        attempts: 3,
        backoff: { type: 'exponential', delay: 2000 }
      });
    } else if (!this.localJobs.has(job.assetId)) {
      this.localJobs.add(job.assetId);
      setImmediate(() => this.process(job)
        .catch((error) => this.logger.error('Local media job failed', error))
        .finally(() => this.localJobs.delete(job.assetId)));
    }
  }

  async onModuleDestroy() {
    await this.worker?.close();
    await this.queue?.close();
  }

  private async process(job: MediaJob) {
    const workDirectory = join(process.env.UPLOAD_DIR ?? join(process.cwd(), 'uploads'), 'work', `${job.assetId}-${randomUUID()}`);
    await mkdir(workDirectory, { recursive: true });
    try {
      const input = await this.resolveInput(job.originalUrl, workDirectory);
      const thumbnail = join(workDirectory, 'cover.jpg');
      const playlist = join(workDirectory, 'index.m3u8');
      await execFileAsync('ffmpeg', ['-y', '-i', input, '-ss', '0.5', '-frames:v', '1', thumbnail]);
      await execFileAsync('ffmpeg', [
        '-y', '-i', input, '-vf', 'scale=-2:720', '-c:v', 'libx264', '-preset', 'veryfast',
        '-c:a', 'aac', '-hls_time', '4', '-hls_playlist_type', 'vod',
        '-hls_segment_filename', join(workDirectory, 'segment-%03d.ts'), playlist
      ]);

      const thumbnailStored = await this.storage.storeFile(
        this.storage.processedKey(job.assetId, thumbnail), thumbnail, 'image/jpeg'
      );
      const files = await readdir(workDirectory);
      for (const file of files.filter((name) => name.endsWith('.ts'))) {
        await this.storage.storeFile(`processed/${job.assetId}/${file}`, join(workDirectory, file), 'video/mp2t');
      }
      const playlistStored = await this.storage.storeFile(
        this.storage.processedKey(job.assetId, playlist), playlist, 'application/vnd.apple.mpegurl'
      );
      await this.prisma.mediaAsset.update({
        where: { id: job.assetId },
        data: {
          thumbnailUrl: thumbnailStored.url,
          hlsUrl: playlistStored.url,
          status: MediaStatus.ready,
          codec: 'h264/aac'
        }
      });
    } catch (error) {
      await this.prisma.mediaAsset.update({ where: { id: job.assetId }, data: { status: MediaStatus.failed } });
      throw error;
    } finally {
      await rm(workDirectory, { recursive: true, force: true });
    }
  }

  private async resolveInput(originalUrl: string, workDirectory: string) {
    const local = this.storage.localPathFor(originalUrl);
    if (local) return local;
    const object = await this.storage.readObject(originalUrl);
    if (!object.Body) throw new Error('Stored media is empty');
    const input = join(workDirectory, 'input.mp4');
    await writeFile(input, await object.Body.transformToByteArray());
    return input;
  }

  private redisConnection() {
    const redisUrl = process.env.REDIS_URL;
    if (!redisUrl) return null;
    const url = new URL(redisUrl);
    return {
      host: url.hostname,
      port: Number(url.port || 6379),
      username: url.username || undefined,
      password: url.password || undefined,
      tls: url.protocol === 'rediss:' ? {} : undefined,
      maxRetriesPerRequest: null
    };
  }
}
