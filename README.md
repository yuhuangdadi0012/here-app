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

The iOS app now supports account registration/login, editable profiles with immutable Here IDs, Keychain session persistence, full-screen recommendation browsing, personalized nearby ranking within strict time/distance filters, following feed/list switching, likes, comments, post sharing, realtime text/emoji/voice messages, persisted notifications and settings, photo/video publishing with a precise place and memory date, and private/public/question/selected-viewer interactive life maps. Safety controls cover sensitive-place redaction, reports, blocks and account deletion.

Public posts enter the protected moderation console before appearing in the app; private posts remain visible only to their owner. Development uploads use the ignored `uploads/` directory. Production can use Cloudflare R2, Redis/BullMQ, FFmpeg-generated thumbnails/HLS and AMap POI search by supplying the environment variables in `.env.example`.

Post media is served through the API, which checks current post access for every read. Before deploying with R2, disable public access to all buckets, domains, or CDN routes that expose post originals or transcodes, and purge any previously cached public copies. Keep the existing R2 base URL setting for recognizing stored object keys. If avatars or voice attachments share that public storage route, plan their migration or delivery separately before disabling it. Production requires a unique, randomly generated `JWT_ACCESS_SECRET` of at least 32 characters.

Release builds require the `HERE_API_BASE_URL` Xcode build setting to point to a reachable HTTPS API ending in `/api`.

Local QA accounts, conversations and the deterministic 34-region footprint dataset are documented in `docs/test-data.md`.

Product intent, communication coverage and launch-blocking gaps are tracked in `docs/product-intent-audit.md`. Review it before each product iteration so Here stays centered on moments, memories and places.

Launch readiness, competitor lessons and the required pre-release check are tracked in `docs/launch-readiness.md`.

## GitHub

Private repository:

`github.com/yuhuangdadi0012/here-app`
