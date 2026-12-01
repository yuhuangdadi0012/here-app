import { LocationVisibilityMode } from '@prisma/client';

export function publicPost<T extends {
  placeId: string | null;
  place: unknown;
  locationVisibilityMode: LocationVisibilityMode;
  isSensitiveLocation: boolean;
  userId: string;
  accessAnswerHash?: string | null;
}>(post: T, viewerId?: string) {
  const { accessAnswerHash: _, ...safe } = post;
  const owner = viewerId === post.userId;
  if (owner || (!post.isSensitiveLocation && post.locationVisibilityMode === LocationVisibilityMode.precise)) {
    return safe;
  }
  return { ...safe, placeId: null, place: null, geohash: null };
}
