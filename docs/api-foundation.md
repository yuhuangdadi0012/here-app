# Here API Foundation

## Current phase

Phase 2 foundation is now in place:

1. Prisma schema
2. PostgreSQL/PostGIS migration scaffold
3. JWT auth
4. User profile endpoints
5. Place discovery endpoints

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

`PATCH /api/users/me`

```json
{
  "nickname": "New Name",
  "bio": "Shenzhen based",
  "city": "Shenzhen",
  "defaultPrivacy": "private"
}
```

### Places

`GET /api/places/search?query=故宫&city=北京市`

`GET /api/places/nearby?latitude=39.9&longitude=116.4&radiusKm=5`

`GET /api/places/:id`

`POST /api/places/custom` requires a bearer token. Sensitive places never expose exact coordinates or addresses.

## Database

Prisma schema:

`apps/api/prisma/schema.prisma`

Initial SQL migration:

`apps/api/prisma/migrations/0001_init/migration.sql`

## Notes

1. Prisma stays on the stable `6.x` line to avoid Prisma 7 config churn during MVP foundation work.
2. Local PostgreSQL/PostGIS and Redis run through Colima and Docker Compose.
