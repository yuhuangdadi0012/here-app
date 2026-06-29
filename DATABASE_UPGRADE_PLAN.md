# Database Upgrade Plan

## Current Schema Strengths

Current Prisma models already cover users, posts, media, places, follows, likes, comments, conversations, message voice/audio metadata, post access grants, selected viewers, blocks, reports, notifications, and feed events.

Important current models:

- `User`
- `Place`
- `Post`
- `MediaAsset`
- `Follow`
- `PostLike`
- `Comment`
- `CommentLike`
- `Conversation`
- `Message`
- `PostAccessGrant`
- `PostAllowedViewer`
- `Block`
- `Report`
- `Notification`
- `FeedEvent`

## Required P0 Schema Additions

### Post content category

Add enum:

```prisma
enum PostContentType {
  travel
  daily
  school
  company
  restaurant
  scenic
  activity
  family
  other
}
```

Add fields to `Post`:

```prisma
contentType PostContentType @default(daily) @map("content_type")
locationVisibilityMode String @default("precise") @map("location_visibility_mode")
```

Recommended later: convert `locationVisibilityMode` to enum after product copy is final.

### Post lifecycle

Add owner operations without deleting rows:

- Keep `PostStatus.deleted` soft delete.
- Add optional `deletedAt DateTime?`.
- Add audit metadata later if moderation grows.

### Timeline indexes

Add indexes:

```prisma
@@index([placeId, status, visibility, shotAt])
@@index([userId, shotAt])
@@index([publishedAt])
@@index([geohash, status])
```

## Required P1 Schema Additions

```prisma
model Trip {
  id          String   @id @default(uuid()) @db.Uuid
  ownerId     String   @map("owner_id") @db.Uuid
  title       String
  description String?
  visibility  PostVisibility @default(private)
  startedAt   DateTime? @map("started_at")
  endedAt     DateTime? @map("ended_at")
  createdAt   DateTime @default(now()) @map("created_at")
  updatedAt   DateTime @updatedAt @map("updated_at")
}

model TripMember {
  id        String   @id @default(uuid()) @db.Uuid
  tripId    String   @map("trip_id") @db.Uuid
  userId    String   @map("user_id") @db.Uuid
  role      String   @default("member")
  joinedAt  DateTime @default(now()) @map("joined_at")

  @@unique([tripId, userId])
}

model TripLocation {
  id        String   @id @default(uuid()) @db.Uuid
  tripId    String   @map("trip_id") @db.Uuid
  placeId   String?  @map("place_id") @db.Uuid
  latitude  Decimal  @db.Decimal(10, 7)
  longitude Decimal  @db.Decimal(10, 7)
  arrivedAt DateTime? @map("arrived_at")
  leftAt    DateTime? @map("left_at")
  order     Int       @default(0)
}

model Collection {
  id        String   @id @default(uuid()) @db.Uuid
  userId    String   @map("user_id") @db.Uuid
  placeId   String   @map("place_id") @db.Uuid
  type      String
  note      String?
  createdAt DateTime @default(now()) @map("created_at")

  @@unique([userId, placeId, type])
}

model UserLocationHistory {
  id        String   @id @default(uuid()) @db.Uuid
  userId    String   @map("user_id") @db.Uuid
  placeId   String?  @map("place_id") @db.Uuid
  latitude  Decimal  @db.Decimal(10, 7)
  longitude Decimal  @db.Decimal(10, 7)
  accuracyMeters Int? @map("accuracy_meters")
  capturedAt DateTime @map("captured_at")
  privacyLevel String @default("private") @map("privacy_level")
}
```

## Spatial Index Plan

- Enable PostGIS in production database.
- Add geography indexes for `places` and `posts`.
- Move `/posts/nearby` from application filtering to SQL `ST_DWithin` once generated geography columns are in place.
- Keep geohash prefix as a portable fallback for environments without PostGIS.

## Data Privacy Rules

- Private memories must never be returned in public feed or public place endpoints.
- Fuzzy posts should store original precise coordinates only if necessary and only in private/internal fields.
- Public API should return rounded coordinates for fuzzy/sensitive content.
- User location history is private by default and separate from posts.
- Deleted account should anonymize identity and hide content, with export/delete policy documented before launch.
