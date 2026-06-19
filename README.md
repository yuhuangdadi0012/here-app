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
3. Docker Desktop
4. Xcode 16+ for iOS development
5. Optional: XcodeGen for project generation

### Bootstrap

```bash
npm install
docker compose up -d
```

### Run

```bash
npm run dev:api
npm run dev:admin
```

## GitHub

Recommended repository name:

`here-app`

Recommended visibility:

`private`

