# Upgrade Roadmap

## Phase 0: Launch Readiness Stabilization

Target: closed TestFlight beta.

- Map-first launch.
- Location permission fallback.
- Nearby distance filters: 100m, 500m, 1km, 5km, 10km.
- Place timeline endpoint and UI.
- Post delete and privacy mutation.
- Publish precise/fuzzy location and content category.
- Home/nearby marker clustering.
- Expanded API smoke test and simulator checklist.

## Phase 1: Place Memory Network

Target: product identity becomes obvious.

- Place detail page v2: photos, videos, stories, timeline, people, hot, latest, my memories, collect, share.
- Personal map v2: by year, city, country, type, private/public.
- Search v2: exact place search plus keyword search inside place memories.
- Recommendation v2: combine place heat, user interests, distance, recency, and safety scores.
- Moderation queue v2: report status, content decision notes, account risk flags.

## Phase 2: Travel And Collaboration

Target: compete with Polarsteps/FindPenguins/Relive use cases.

- Trip creation with start/end.
- Route recording with battery-aware sampling.
- Trip locations and timeline.
- Joint trip invite and member roles.
- Trip recap page.
- Optional 3D/flyover route prototype.

## Phase 3: Growth And Platform

Target: sustainable consumer product.

- Web share pages for public places and public memories.
- City and place rankings.
- Place collections and checklists.
- AI recap generation.
- Export/print memory albums.
- Cloud storage tiers and privacy premium features.

## First P0 Sprint Plan

| Workstream | Deliverable | Acceptance Criteria |
|---|---|---|
| Map-first entry | `RootView` launches `.map` | Fresh app launch opens map; debug env can still override |
| Permission fallback | Location denied UI | User sees why location is needed, can open settings, search manually, or continue city-level |
| Nearby filters | Radius menu update | 100m/500m/1km/5km/10km works against `/posts/nearby` |
| Post lifecycle | Delete + privacy update APIs | Owner can delete and change private/friends/public/question visibility |
| Place timeline | API + UI buckets | Place detail can display today/week/month/year/history |
| Publish metadata | content category + precise/fuzzy | Payload persists fields and recommendation can use category |
| Clustering | shared cluster helper | 100+ posts do not create unusable marker pile |
| QA | smoke + simulator checklist | `npm run lint`, API smoke, iOS Debug build, iOS Release build pass |

## Execution Rules

- Implement one P0 module at a time.
- After each module, run lint/build/smoke or document why it cannot run.
- Keep privacy defaults conservative.
- Do not add heavy architecture before a simple working version exists.
- Avoid large refactors while behavior is changing; split large Swift files after P0 flows are stable.
