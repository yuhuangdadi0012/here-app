import { PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { Injectable } from '@nestjs/common';
import { createReadStream } from 'node:fs';
import { copyFile, mkdir, writeFile } from 'node:fs/promises';
import { basename, join, resolve } from 'node:path';

@Injectable()
export class MediaStorageService {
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

  localPathFor(url: string) {
    if (!url.startsWith('/uploads/')) return null;
    return join(this.uploadDirectory, url.replace('/uploads/', ''));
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
