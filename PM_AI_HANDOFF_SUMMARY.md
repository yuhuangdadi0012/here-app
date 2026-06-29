# PM / AI Handoff Summary

Use this file when handing the project to another AI, PM, engineer, or designer.

## Product

Name: Here / 此地  
Launch region: China first  
Platform focus: iOS first  
Positioning: place memory network + map social + travel record + nearby content stream.

Core promise:

- Every real place can store photos, videos, stories, timelines, people, current moments, and historical memories.
- Users can record travel, school, workplace, neighborhoods, restaurants, scenic spots, airports, exhibitions, construction sites, and family/home-area memories.
- Privacy is central: not every location memory is public, and precise real-time location must not be exposed by default.

## Existing Implementation

Frontend:

- Native SwiftUI iOS app in `apps/ios/Sources`.
- Main tabs: home feed, map, publish, inbox, profile.
- Key files: `RootView.swift`, `FeedView.swift`, `MapPreviewView.swift`, `PublishView.swift`, `InboxView.swift`, `ProfileView.swift`, `LocationDetailView.swift`, `APIClient.swift`.

Backend:

- NestJS API in `apps/api/src`.
- Prisma schema in `apps/api/prisma/schema.prisma`.
- PostgreSQL database.
- R2-compatible object storage fallback to local uploads.
- BullMQ/Redis/ffmpeg video processing path.

## What Works

- Auth.
- Public feed.
- Nearby feed.
- Following feed.
- Photo/video publishing.
- Place search and custom place creation.
- Place content page with keyword/date/sort/layout modes.
- Like/comment/share.
- Comment replies, likes, and reports.
- Public profiles with follow/private message/report/block.
- Direct messages, post shares, voice messages.
- Notifications.
- Settings, blocked users, account deletion.
- Profile editing and personal map memory view.

## Biggest Gaps

- App opens to feed instead of map.
- No complete permission denied fallback.
- No dedicated place timeline API.
- No trip/travel data model.
- No collections/saved places model.
- No private user location history model.
- No explicit publish content category.
- No explicit user-controlled precise/fuzzy location option.
- No post delete/privacy mutation API exposed.
- Marker clustering is inconsistent.
- Upload retry/progress is weak.
- UI tests are missing.

## Next P0 Execution Order

1. Map-first default entry and permission fallback.
2. Nearby radius filters and marker clustering.
3. Publish category and location precision controls.
4. Post delete/privacy mutation API and UI.
5. Place timeline API and UI.
6. Expanded smoke test and simulator checklist.

## Important Product Rules

- Default private is safer than default public.
- Public content should go through moderation.
- Real-time precise location should never be exposed by default.
- Fuzzy/sensitive location needs both server enforcement and user-facing controls.
- "此刻" means fresh nearby/current content.
- "回忆" means historical place/time content.
- Place pages are more important than generic feeds for long-term differentiation.
