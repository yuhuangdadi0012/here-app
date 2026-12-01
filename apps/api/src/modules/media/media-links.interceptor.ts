import { CallHandler, ExecutionContext, Injectable, NestInterceptor } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { map } from 'rxjs';
import { AdminPostsController } from '../posts/admin-posts.controller';

export const MEDIA_AUDIENCE = 'here-post-media';

@Injectable()
export class MediaLinksInterceptor implements NestInterceptor {
  constructor(private readonly jwt: JwtService) {}

  intercept(context: ExecutionContext, next: CallHandler) {
    const { user } = context.switchToHttp().getRequest();
    const admin = context.getClass() === AdminPostsController;
    const links = new Map<string, string>();
    return next.handle().pipe(map((response: unknown) => {
      const rewrite = (input: unknown, publicOnly = false): unknown => {
        if (Array.isArray(input)) return input.map((value) => rewrite(value, publicOnly));
        if (!input || Object.getPrototypeOf(input) !== Object.prototype) return input;
        const record = input as Record<string, unknown>;
        const assetId = record.id;
        if (typeof assetId === 'string' && 'mediaType' in record && 'originalUrl' in record) {
          const key = `${assetId}:${publicOnly}`;
          let base = links.get(key);
          if (!base) {
            const ticket = this.jwt.sign({ assetId, viewerId: user?.id, admin, publicOnly }, { audience: MEDIA_AUDIENCE, expiresIn: '30m' });
            base = `/api/posts/media/${assetId}/${ticket}`;
            links.set(key, base);
          }
          return {
            ...record,
            originalUrl: record.originalUrl ? `${base}/original` : null,
            thumbnailUrl: record.thumbnailUrl ? `${base}/cover.jpg` : null,
            hlsUrl: record.hlsUrl ? `${base}/index.m3u8` : null
          };
        }
        const isPublicPost = record.visibility === 'public' && record.status === 'published';
        return Object.fromEntries(
          Object.entries(record).map(([key, value]) => [key, rewrite(value, publicOnly || isPublicPost)])
        );
      };
      return rewrite(response);
    }));
  }
}
