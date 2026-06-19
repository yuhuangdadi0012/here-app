# Here API Foundation

## Current phase

Phase 2 foundation is now in place:

1. Prisma schema
2. PostgreSQL/PostGIS migration scaffold
3. JWT auth
4. User profile endpoints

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

## Database

Prisma schema:

`apps/api/prisma/schema.prisma`

Initial SQL migration:

`apps/api/prisma/migrations/0001_init/migration.sql`

## Notes

1. The machine still does not have Docker installed, so database runtime has not been launched locally yet.
2. Prisma was pinned to `6.16.2` to avoid Prisma 7 config churn during MVP foundation work.

