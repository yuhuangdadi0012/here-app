# API Upgrade Plan

## Current API Coverage

Current API already includes:

- `POST /auth/register`
- `POST /auth/login`
- `GET /posts/feed`
- `GET /posts/nearby`
- `GET /posts/following`
- `GET /posts/mine`
- `POST /posts`
- `GET /posts/place/:placeId`
- `POST /posts/:id/unlock`
- `POST /posts/:id/like`
- `GET /posts/:id/comments`
- `POST /posts/:id/comments`
- `POST /posts/comments/:id/like`
- `POST /posts/:id/share`
- `POST /posts/:id/events`
- `GET /places/search`
- `GET /places/nearby`
- `GET /places/:id`
- `POST /places/custom`
- `GET /users/me`
- `PATCH /users/me`
- `POST /users/me/avatar`
- `DELETE /users/me`
- `GET /users/me/stats`
- `GET /users/me/followers`
- `GET /users/me/following`
- `GET /users/me/mutuals`
- `GET /users/:id/profile`
- `POST /users/:id/follow`
- `GET /messages/conversations`
- `POST /messages/direct/:userId`
- `GET /messages/conversations/:id`
- `POST /messages/conversations/:id`
- `POST /messages/conversations/:id/voice`
- `GET /notifications`
- `PATCH /notifications/read-all`
- `POST /safety/reports`
- `GET /safety/blocks`
- `POST /safety/blocks/:id`

## P0 APIs To Add

### Place timeline

`GET /places/:id/timeline`

Query:

- `from`
- `to`
- `bucket=today|week|month|year|all`
- `scope=public|mine|all_visible`

Response:

- place summary
- time buckets
- latest posts
- hot posts
- my memories
- contributor count

### Post privacy update

`PATCH /posts/:id/privacy`

Body:

- `visibility`
- `accessQuestion`
- `accessAnswer`
- `selectedViewerIds`
- `locationVisibilityMode`

Rules:

- owner only
- moving from private to public sets `pending_review`
- moving to private removes from public feeds immediately

### Post delete

`DELETE /posts/:id`

Rules:

- owner only
- soft delete
- remove from feeds and maps
- media can remain in storage until retention cleanup job

### User footprint

`GET /users/me/footprint`

Query:

- `year`
- `country`
- `city`
- `contentType`
- `visibility`

Response:

- grouped places
- counts
- coordinates respecting privacy

### Hot places and city content

`GET /places/hot`

`GET /cities/:city/content`

Use these to power discovery without overloading generic feed endpoints.

## P1 APIs To Add

- `POST /trips`
- `GET /trips/:id`
- `PATCH /trips/:id`
- `POST /trips/:id/locations`
- `POST /trips/:id/members`
- `DELETE /trips/:id/members/:userId`
- `GET /trips/:id/timeline`
- `GET /trips/:id/summary`
- `POST /collections`
- `GET /collections`
- `DELETE /collections/:id`
- `POST /location-history`
- `GET /location-history/summary`

## API Quality Rules

- Every feed endpoint must paginate with cursor or timestamp before open beta.
- Every location endpoint must document coordinate precision rules.
- Every media upload endpoint must return a stable upload state.
- Every private/public transition must create a moderation or audit event.
- API errors should be user-readable in Chinese for the iOS client.
