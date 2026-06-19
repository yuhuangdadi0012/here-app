export type Visibility = 'private' | 'friends' | 'public';

export type PostStatus =
  | 'draft'
  | 'pending_review'
  | 'published'
  | 'rejected'
  | 'hidden'
  | 'deleted';

export type FeedType = 'recommend' | 'nearby' | 'following';

export const launchStrategy = {
  market: 'CN',
  client: 'ios-first',
  defaultVisibility: 'private'
} as const;

