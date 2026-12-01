import { DeleteObjectCommand, GetObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { Injectable, Logger, NotFoundException } from '@nestjs/common';
import type { Response } from 'express';
import { createReadStream } from 'node:fs';
import { copyFile, mkdir, rm, writeFile } from 'node:fs/promises';
import { basename, join, resolve } from 'node:path';
import { Readable } from 'node:stream';

@Injectable()
export class MediaStorageService {
  private readonly logger = new Logger(MediaStorageService.name);
  private readonly bucket = process.env.R2_BUCKET ?? process.env.CLOUDFLARE_R2_BUCKET;
  private readonly publicBaseUrl = (process.env.R2_PUBLIC_BASE_URL ?? process.env.CLOUDFLARE_R2_PUBLIC_BASE_URL)?.replace(/\/$/, '');
  private readonly client = this.createClient();
  private readonly uploadDirectory = process.env.UPLOAD_DIR ?? resolve(__dirname, '../../../../../uploads');

  get usesR2() {
    return Boolean(this.client && this.bucket && this.publicBaseUrl);
  }

  async storeBuffer(key: string, buffer: Buffer, contentType: string) {
    if (this.usesR2) {
      await this.client!.send(new PutObjectCommand({
        Bucket: this.bucket!,
        Key: key,
        Body: buffer,
        ContentType: contentType
      }));
      return { key, url: `${this.publicBaseUrl}/${key}` };
    }
    const path = join(this.uploadDirectory, key);
    await mkdir(join(path, '..'), { recursive: true });
    await writeFile(path, buffer);
    return { key, url: `/uploads/${key}`, localPath: path };
  }

  async storeFile(key: string, path: string, contentType: string) {
    if (this.usesR2) {
      await this.client!.send(new PutObjectCommand({
        Bucket: this.bucket!,
        Key: key,
        Body: createReadStream(path),
        ContentType: contentType
      }));
      return { key, url: `${this.publicBaseUrl}/${key}` };
    }
    const destination = join(this.uploadDirectory, key);
    await mkdir(join(destination, '..'), { recursive: true });
    await copyFile(path, destination);
    return { key, url: `/uploads/${key}`, localPath: destination };
  }

  async deleteObject(key: string) {
    try {
      if (this.usesR2) {
        await this.client!.send(new DeleteObjectCommand({ Bucket: this.bucket!, Key: key }));
      } else {
        await rm(join(this.uploadDirectory, key), { force: true });
      }
    } catch (error) {
      this.logger.warn('Unable to remove abandoned media object', error);
    }
  }

  localPathFor(url: string) {
    if (!url.startsWith('/uploads/')) return null;
    return join(this.uploadDirectory, url.replace('/uploads/', ''));
  }

  async sendMedia(url: string, range: string | undefined, response: Response) {
    response.set('Cache-Control', 'private, no-store');
    const localPath = this.localPathFor(url);
    if (localPath) {
      return new Promise<void>((resolve, reject) => {
        response.sendFile(localPath, { cacheControl: false }, (error) => {
          if (!error) resolve();
          else if (response.headersSent) { response.destroy(); resolve(); }
          else if ((error as { status?: number }).status === 416) { response.sendStatus(416); resolve(); }
          else reject(new NotFoundException());
        });
      });
    }
    const object = await this.readObject(url, range).catch(() => null);
    if (!(object?.Body instanceof Readable)) throw new NotFoundException();
    if (object.ContentType) response.type(object.ContentType);
    if (object.ContentLength != null) response.set('Content-Length', String(object.ContentLength));
    response.set('Accept-Ranges', 'bytes');
    if (object.ContentRange) response.status(206).set('Content-Range', object.ContentRange);
    object.Body.on('error', () => response.destroy());
    response.on('close', () => (object.Body as Readable).destroy());
    object.Body.pipe(response);
  }

  async readObject(url: string, range?: string) {
    const prefix = this.publicBaseUrl ? `${this.publicBaseUrl}/` : undefined;
    if (!this.client || !this.bucket || !prefix || !url.startsWith(prefix)) throw new NotFoundException();
    return this.client.send(new GetObjectCommand({
      Bucket: this.bucket, Key: url.slice(prefix.length), Range: range
    }));
  }

  processedKey(assetId: string, path: string) {
    return `processed/${assetId}/${basename(path)}`;
  }

  private createClient() {
    const accountId = process.env.R2_ACCOUNT_ID ?? process.env.CLOUDFLARE_ACCOUNT_ID;
    const accessKeyId = process.env.R2_ACCESS_KEY_ID ?? process.env.CLOUDFLARE_R2_ACCESS_KEY_ID;
    const secretAccessKey = process.env.R2_SECRET_ACCESS_KEY ?? process.env.CLOUDFLARE_R2_SECRET_ACCESS_KEY;
    if (!accountId || !accessKeyId || !secretAccessKey) return null;
    return new S3Client({
      region: 'auto',
      endpoint: `https://${accountId}.r2.cloudflarestorage.com`,
      credentials: { accessKeyId, secretAccessKey }
    });
  }
}
