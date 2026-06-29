# Test Report

## Current Automated Test Assets

Primary smoke test:

- `apps/api/scripts/smoke-api.mjs`

Coverage includes:

- health check
- login
- public feed
- place search
- place keyword search
- nearby radius correctness
- custom place de-duplication
- private photo publish
- post like toggle and liked state
- comment creation
- comment like and liked state
- comment report
- blocked users list
- direct conversation
- text message
- voice message
- notifications list

## Commands To Run For Current Baseline

```bash
npm run lint
npm run build:api
npm run build:admin
DATABASE_URL=postgresql://postgres:postgres@localhost:5432/here REDIS_URL=redis://localhost:6379 JWT_SECRET=dev-secret npm --workspace @here/api run start
npm --workspace @here/api run smoke
xcodebuild -project apps/ios/Here.xcodeproj -scheme Here -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
xcodebuild -project apps/ios/Here.xcodeproj -scheme Here -configuration Release -destination 'generic/platform=iOS' build
```

## Manual QA Scenarios Required For P0

| Scenario | Status | Notes |
|---|---|---|
| First open app | Needs re-test after map-first change | Should open map |
| Allow location | Existing behavior works partially | Needs clear current-place name |
| Deny location | Weak | Needs fallback UI |
| No uploaded content | Partial | Empty states exist but onboarding weak |
| Upload photo | Covered by API smoke | Needs iOS simulator manual test |
| Upload video | Backend exists | Needs ffmpeg/R2/Redis integration test |
| Public visibility | Partial | Pending review path exists |
| Friends/selected visibility | Partial | Selected friends exists; friends visibility needs polish |
| Only me | Covered by smoke | Works private publish |
| Manual place selection | Partial | Search/tap exist |
| Nearby no content | Partial | Empty state exists |
| Nearby many content | Not sufficient | Marker clustering needed |
| Fast map zoom | Not sufficient | Cluster/perf needed |
| Slow network | Not sufficient | Need retry/skeleton tests |
| Upload failure | Not sufficient | Need draft/retry |
| Delete content | Missing | Add API/UI |
| Modify privacy | Missing | Add API/UI |
| View place detail | Partial | Search/sort/date/grid/feed exist |
| View personal map | Partial | Good base; filters need expand |
| View trip mode | Partial visual only | No trip data model |

## New Tests To Add In P0

- API smoke: `GET /places/:id/timeline`.
- API smoke: `PATCH /posts/:id/privacy`.
- API smoke: `DELETE /posts/:id`.
- API smoke: nearby supports 100m/500m/1km/5km/10km without fallback pollution.
- API smoke: fuzzy public post does not expose precise coordinates.
- iOS build check with `HERE_START_TAB=map` debug launch.
- Manual simulator checklist for comment avatar to profile to private message.
- Manual simulator checklist for profile stats social list to profile/chat.

## Current Test Result

Last known passing baseline before this audit:

- `npm run lint`: pass
- `npm run build:api`: pass
- `npm run build:admin`: pass
- API smoke: pass
- iOS Debug simulator build: pass
- iOS Release generic build: pass

This document-only audit should not change runtime behavior. Re-run baseline after committing the documentation package.
