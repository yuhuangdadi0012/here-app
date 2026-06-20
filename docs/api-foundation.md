# Here API Foundation

## Current phase

The local social MVP foundation is now in place:

1. Prisma schema
2. PostgreSQL/PostGIS migration scaffold
3. JWT auth
4. User profile endpoints
5. Place discovery endpoints
6. Photo/video media delivery and dated publishing
7. Recommendation, nearby and following feeds
8. Likes, comments, follows and shares
9. Conversations and direct messages
10. Persisted notifications and user privacy settings
11. Reports, blocks and account deletion
12. Feed analytics and JWT-authenticated WebSocket delivery
13. R2-compatible storage and Redis/FFmpeg video processing

## Endpoints

Base prefix:

`/api`

### Health

`GET /api/health`

### Auth

`POST /api/auth/register`

```json
{
  "email": "user@example.com",
  "nickname": "HereUser",
  "password": "secret123"
}
```

`POST /api/auth/login`

```json
{
  "email": "user@example.com",
  "password": "secret123"
}
```

### Users

`GET /api/users/me`

Header:

`Authorization: Bearer <accessToken>`

`GET /api/users/me/stats` returns the signed-in user's follower, following, mutual-follow, public-like and post counts.

`GET /api/users/me/followers`

`GET /api/users/me/following`

`GET /api/users/me/mutuals`

`GET /api/users/:id/profile`

`POST /api/users/:id/follow` toggles the relationship.

`PATCH /api/users/me`

```json
{
  "nickname": "New Name",
  "bio": "Shenzhen based",
  "city": "Shenzhen",
  "defaultPrivacy": "private",
  "allowNearbyDiscovery": true,
  "preciseLocationWarning": true,
  "messagePrivacy": "following",
  "memoryReminders": true
}
```

### Places

`GET /api/places/search?query=故宫&city=北京市`

`GET /api/places/nearby?latitude=39.9&longitude=116.4&radiusKm=5`

`GET /api/places/:id`

`POST /api/places/custom` requires a bearer token. Sensitive places never expose exact coordinates or addresses.

### Posts

`DELETE /api/users/me` anonymizes the account and removes its content from distribution.

`POST /api/posts` requires a bearer token and `multipart/form-data`:

- `media`: supported image or MP4/MOV video, maximum 100 MB
- `placeId`: UUID of an existing place
- `description`: memory text
- `visibility`: `private` or `public`
- `shotAt`: ISO-8601 date for the memory
- `type`: `photo` or `video`

`GET /api/posts/mine` returns up to 500 of the signed-in user's posts for profile-map rendering, including private and moderation states.

`GET /api/posts/feed` returns heat-ranked reviewed public posts.

`GET /api/posts/nearby?latitude=31.2304&longitude=121.4737&radiusKm=10&timeRange=week`

`GET /api/posts/following` requires a bearer token.

`POST /api/posts/:id/like` toggles the signed-in user's like.

`GET /api/posts/:id/comments`

`POST /api/posts/:id/comments` accepts `{ "text": "..." }`.

`POST /api/posts/:id/share` records a share.

`POST /api/posts/:id/events` records recommendation impressions and engagement events.

Private posts publish immediately; public posts enter `pending_review`.

### Messages

All message endpoints require a bearer token:

- `GET /api/messages/conversations`
- `POST /api/messages/direct/:userId`
- `GET /api/messages/conversations/:id`
- `POST /api/messages/conversations/:id` accepts text, a shared `postId`, or both

Realtime clients connect to `/realtime?token=<accessToken>` using WebSocket.

### Notifications and safety

- `GET /api/notifications`
- `PATCH /api/notifications/read-all`
- `POST /api/safety/reports`
- `GET /api/safety/blocks`
- `POST /api/safety/blocks/:userId`

### Moderation

The following endpoints require a bearer token whose email appears in `ADMIN_EMAILS`:

- `GET /api/admin/posts/pending`
- `POST /api/admin/posts/:id/approve`
- `POST /api/admin/posts/:id/reject`

The admin console stores its token in tab-scoped `sessionStorage`; closing the tab clears the browser session.

Local media is stored under `uploads/`. When Cloudflare R2 variables are configured, originals and FFmpeg derivatives are stored in R2; videos are processed through BullMQ/Redis into thumbnails and HLS playlists.

The deterministic local social and province-level map dataset is documented in `docs/test-data.md`.

## Database

Prisma schema:

`apps/api/prisma/schema.prisma`

SQL migrations:

`apps/api/prisma/migrations/0001_init/migration.sql`

`apps/api/prisma/migrations/0002_social_interactions/migration.sql`

`apps/api/prisma/migrations/20260619164401_launch_capabilities/migration.sql`

## Notes

1. Prisma stays on the stable `6.x` line to avoid Prisma 7 config churn during MVP foundation work.
2. Local PostgreSQL/PostGIS and Redis run through Colima and Docker Compose.
