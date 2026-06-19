# Here

Here is a location-first memory and social product for China launch, starting with an Apple-first client.

## Monorepo

1. `apps/ios`: Native SwiftUI iOS app
2. `apps/api`: NestJS backend API
3. `apps/admin`: Next.js admin console
4. `packages/shared`: Shared TypeScript types and enums

## Product scope

The MVP validates one loop:

`publish with place -> moderation -> feed/map distribution -> social interaction -> revisit`

## Local development

### Requirements

1. Node.js 22+
2. npm 10+
3. Colima, Docker CLI and Docker Compose
4. Xcode 16+ for iOS development
5. Optional: XcodeGen for project generation

### Bootstrap

```bash
npm install
colima start
npm run db:start
npm run db:migrate
npm run db:seed
```

### Run

```bash
npm run dev:api
npm run dev:admin
```

The local API uses `http://localhost:3001/api`; PostgreSQL and Redis run in containers.

### iOS

```bash
xcodegen generate --spec apps/ios/project.yml --project apps/ios
open apps/ios/Here.xcodeproj
```

The iOS simulator connects to the local API at `http://127.0.0.1:3001/api`. A physical iPhone must use the Mac's LAN address or a development tunnel instead.

The iOS app now supports account registration/login, Keychain session persistence, full-screen recommendation browsing, nearby map/feed switching, following feed/list switching, likes, comments, post sharing, direct messages, precise-place photo publishing with a memory date, and a transparent profile overlay on the user's interactive world map. Followers, following, mutuals and public profiles are navigable instead of placeholder controls.

Public posts enter the protected moderation console before appearing in the app; private posts remain visible only to their owner. Development uploads are written to the ignored `uploads/` directory.

Local QA accounts, conversations and the deterministic 34-region footprint dataset are documented in `docs/test-data.md`.

Product intent, communication coverage and launch-blocking gaps are tracked in `docs/product-intent-audit.md`. Review it before each product iteration so Here stays centered on moments, memories and places.

## GitHub

Private repository:

`github.com/yuhuangdadi0012/here-app`
