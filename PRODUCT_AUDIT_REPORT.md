# Here / 此地 Product Audit Report

Audit date: 2026-06-29  
Scope: iOS app, NestJS API, Prisma/PostgreSQL schema, media pipeline, privacy/safety, core user flows.

## Executive Summary

Here is already beyond a static prototype: it has a real iOS shell, authenticated API, map views, photo/video posting, place search, comments, likes, shares, direct messages, voice messages, notifications, reports, blocks, profile editing, R2-compatible media storage, and a BullMQ/ffmpeg video processing path.

The product gap is now structural, not cosmetic. The app needs to become map-first, place-first, time-aware, privacy-safe, and testable at scale. The current implementation can support a closed beta, but it is not yet ready for public App Store launch because travel models, place timelines, robust location privacy, marker clustering, upload resilience, and release-grade QA are incomplete.

## Current Completed Capabilities

- iOS navigation: `FeedView`, `MapPreviewView`, `PublishView`, `InboxView`, `ProfileView` are implemented under `apps/ios/Sources`.
- Feed: recommended, nearby, following, and travel discovery content channels exist.
- Douyin-like interaction rail: `ImmersivePostView` supports avatar, like, comment, share, and location actions.
- Nearby feed: backend scores public nearby content using distance, heat, recency, and user preference terms from interests/events.
- Place search: `PlacesService` searches local places and can import AMap POIs when `AMAP_WEB_SERVICE_KEY` is configured.
- Place detail: `LocationDetailView` supports map preview, keyword search, date filter, newest/hot sort, grid layout, and paging feed layout.
- Publishing: users can select photo/video, search or tap a map place, add text, set captured time, choose private/public/question/selected-friends visibility, and upload.
- Privacy basics: private default, answer-required unlock, selected viewers, blocked users, account deletion, reporting, and sensitive place fuzzing exist.
- Media pipeline: `MediaStorageService` supports local storage or Cloudflare R2-compatible object storage; `MediaProcessingService` supports ffmpeg thumbnail/HLS processing with BullMQ when Redis is configured.
- Messaging: direct conversations, text, post sharing, voice recording/upload, realtime refresh, and notifications exist.
- Profile: editable avatar/name/bio/gender/birthday/interests, social stats, social lists, settings, and public memory maps exist.
- API smoke test: `apps/api/scripts/smoke-api.mjs` covers auth, feed, place search, nearby radius, custom place de-dupe, publish, likes, comments, reports, blocks, direct messages, voice, and notifications.

## Missing Or Incomplete Capabilities

- Map-first launch: `RootView` still defaults to `.feed`; product strategy says the app should open on the map.
- Location permission fallback: `LocationManager` does not expose denied/restricted states into a clear UI flow with city/search fallback.
- Marker clustering: personal profile has client-side grouping, but home/nearby/place maps still render individual annotations and can crowd or lag.
- Place timeline: current place detail fetches posts, but there is no dedicated timeline API for today/week/month/year/history buckets.
- Trips: there are no `trips`, `trip_members`, `trip_locations`, route points, or collaborative travel models.
- Collections: there is no first-class saved-place / want-to-go / visited list model.
- User location history: no separate privacy-safe `user_location_history` table for private footprint history.
- Post content taxonomy: `PostType` only distinguishes media format; it does not capture travel/daily/school/company/restaurant/scenic/activity categories.
- Precise vs fuzzy publish control: server fuzzes sensitive places, but users cannot explicitly choose precise/fuzzy per post in the current publish form.
- Delete/change privacy for posts: requested API list requires deleting content and modifying privacy; those are not exposed in current client/API.
- Upload resilience: no visible retry queue, background upload, per-file progress, or resumable large-video upload.
- Recommendation operations: event logging exists, but there is no offline job, ranking dashboard, or abuse-resistant recommendation review.
- Safety operations: reports can be created, but reviewer tooling and automated moderation status workflows are still thin.
- Real launch observability: no crash reporting, analytics dashboard, upload failure metrics, or map latency monitoring.

## Experience Issues

- The product promise is "地点记忆网络", but first launch still behaves like a content feed instead of a living map.
- Nearby distance options currently emphasize 1km/10km/50km/500km; requested beta options need 100m/500m/1km/5km/10km.
- Users who deny location are silently pushed toward Shanghai fallback behavior rather than a respectful fallback explanation.
- Place detail has useful search/sort/date tools, but lacks a stronger information hierarchy: place identity, timeline, people, public/private memory split, and collection/share actions.
- Publish flow is powerful but compressed into one bottom panel; precise/fuzzy location, content category, visibility, and upload state need clearer staged decisions.
- Public profile maps can look visually crowded because identity cards and map markers compete for space on smaller screens.
- Empty states exist in places, but onboarding and permission empty states are not yet launch-grade.

## Code Structure Risks

- Several large Swift files combine many views in one file, especially `FeedView.swift` and `ProfileView.swift`. This makes regression testing and targeted changes harder.
- API routes are functional, but product modules for trips, collections, timelines, and privacy settings are not separated yet.
- Recommendation logic is embedded in `PostsService`; as ranking grows, it should be extracted behind a scoring module.
- Location distance filtering in `PostsService.nearby` loads up to 300 posts and filters in application code; this will not scale for city-level content.
- Places use PostGIS queries, but post distance queries do not yet use geospatial indexes.
- iOS has no dedicated UI test target or snapshot testing for critical map/profile/comment flows.

## Database Expansion Assessment

Current schema supports the MVP social graph and media publishing, but future expansion needs new models and indexes:

- Add `Trip`, `TripMember`, `TripLocation`, and optionally `TripRoutePoint`.
- Add `Collection` or `SavedPlace` for want-to-go, visited, favorites, and private lists.
- Add `UserLocationHistory` for private footprints separate from public posts.
- Add `PrivacySetting` only if settings grow beyond the current `User` columns.
- Add `PostContentType` enum for travel, daily, school, company, restaurant, scenic, activity, family, other.
- Add explicit `locationVisibilityMode` or `locationPrecisionMode` for precise/fuzzy/hidden.
- Add geospatial indexes or generated geography columns for `posts`.

## Performance Bottlenecks

- Nearby public post lookup is application-filtered after fetching candidates.
- Map annotations are not consistently clustered across all map surfaces.
- Feed video playback uses inline `VideoPlayer` per cell and can become heavy without preloading/pause discipline.
- Image loading uses `AsyncImage`; there is no app-wide disk cache policy beyond URLCache cleanup.
- Uploads are single request multipart bodies; large video retries require re-uploading the entire file.
- No pagination on several client calls that currently request 100-500 items.

## Safety And Privacy Risks

- Default privacy is private, which is good, but public posting still needs clearer user-facing privacy copy.
- Sensitive place fuzzing exists, but user-selected fuzzy location is missing.
- Real-time location must never be inferred from posts without delay/fuzzing; this should be formalized in product rules.
- Account deletion anonymizes user and hides posts, but data export/delete compliance needs formal policy and operational logs.
- Reports exist, but moderation tooling and SLA/status visibility are insufficient for public launch.
- `Ghost Mode`-like hidden map/nearby discovery controls should be elevated in onboarding and settings.

## First P0 Implementation Plan

1. Make map the default launch surface and add a first-run location permission/fallback panel.
2. Add home/nearby marker clustering and a "tap cluster to zoom" behavior.
3. Add explicit publish controls for precise vs fuzzy location and content category.
4. Add place timeline API and UI sections: today, this week, this month, this year, historical, my memories.
5. Add post delete and privacy update APIs plus iOS actions.
6. Add distance filters 100m, 500m, 1km, 5km, 10km for nearby content.
7. Expand smoke tests for map-first, post privacy mutation, post deletion, and place timeline.
8. Split large Swift view files after behavior is stable, not before.

## Competitor Sources Used

- Polarsteps: https://www.polarsteps.com/
- FindPenguins: https://findpenguins.com/
- Relive: https://www.relive.com/
- Snap Map Support: https://help.snapchat.com/hc/en-us/sections/5689786363284-Snap-Map
- Snapchat Ghost Mode: https://help.snapchat.com/hc/en-us/articles/7012322854932-How-do-I-turn-on-Ghost-Mode
- Apple Photos location map: https://support.apple.com/en-ca/guide/iphone/iph390138909/ios
