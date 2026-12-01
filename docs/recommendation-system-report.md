# Here Recommendation System Report

Delivery date: 2026-08-21
Algorithm version: `here-rec-v1`

## Outcome

Here now has a behavior-driven, session-aware recommendation V1 integrated into the existing NestJS API and SwiftUI app. It replaces the former single formula (`likes + comments + shares - age`) with observable events, layered interests, multi-source candidate labels, configurable ranking, diversity re-ranking, auditable delivery logs, and next-batch adaptation.

This is intentionally an engineering foundation rather than a claim of parity with Douyin's production ML system. It is sized for Here's current corpus and keeps a compatible path to collaborative filtering, embeddings and learned ranking.

## Request Flow

1. iOS creates one recommendation session UUID per app launch.
2. `GET /api/posts/feed` accepts `sessionId`, `limit` (10-30), and optional coordinates.
3. The API applies publish status, public visibility, active-user and bidirectional block filters before scoring.
4. A bounded pool is labeled by interest, creator, following, location, trending, fresh and discovery recall sources.
5. Ranking combines behavior quality, interest, creator affinity, social relationship, location, freshness, engagement and exploration, then subtracts negative affinity.
6. Re-ranking penalizes creator, category and place repetition and inserts deterministic exploration slots.
7. The response preserves `{ items }` compatibility and adds batch/session/version metadata plus an explanation on each post.
8. Delivery rows store the score breakdown. iOS events reference that delivery context; the server verifies it before accepting position and algorithm metadata.
9. A new event invalidates the Redis/local profile cache, so the next feed request rebuilds the profile from PostgreSQL events.

## Data Model

### `feed_events`

Added trusted context and watch fields:

- `session_id`, `recommendation_id`, `feed_position`, `algorithm_version`
- `watch_time_ms`, `media_duration_ms`, `watch_ratio`
- Events for start/playback, completion, exit, rapid skip, skip, negative feedback, favorite/follow, creator visit and location click

### `recommendation_sessions`

Tracks user, algorithm version, deterministic experiment variant, start time and last activity. Exact device coordinates are not stored.

### `recommendation_impressions`

Stores each delivered post's batch ID, position, recall sources, primary explanation, total score, score breakdown, variant and exploration flag. This supports debugging, replay and offline evaluation.

### `recommendation_profiles`

Stores short-, medium- and long-term topic maps, negative signals, creator and location affinities, average watch ratio and event count. Profiles are rebuildable from source events; Redis is only a cache.

## Behavior Semantics

| Behavior | Treatment |
| --- | --- |
| Impression/video start/play/pause | Observation only; not positive intent |
| Long dwell or high watch ratio | Positive with modest weight |
| Complete/replay | Stronger content and creator reinforcement |
| Like/comment/share/favorite/follow | Strong explicit positive signals |
| Creator profile/location click | Medium positive intent |
| Rapid skip/skip | Negative with stronger weight for rapid skip |
| Not interested/hide | Strong negative topic and creator affinity |
| Block/report | Highest negative weight and hard candidate exclusion where applicable |

Time decay uses approximate half-lives of 6 hours for short-term, 7 days for medium-term, and 45 days for long-term interests. Negative signals decay over 14 days. These values are rule-based V1 defaults, not learned parameters.

## Ranking And Configuration

Default weights are centralized in environment variables:

```text
interest       0.24
watch quality  0.23
creator        0.11
social         0.10
location       0.10
freshness      0.09
engagement     0.08
exploration    0.05
negative      -0.32
```

Other controls include candidate pool size, profile-cache TTL, seen window, maximum creator frequency and exploration rate. `control` and `explore_10` are deterministically assigned and recorded with every batch.

Quality uses smoothed completion, positive interaction and watch-ratio signals, with negative-rate subtraction. Smoothing prevents a post with one lucky event from dominating a low-volume corpus.

## iOS Integration

- Sends the app-launch session ID and transient location with the feed request.
- Reads the server recommendation context attached to each post.
- Records impression, video start, dwell/exit, rapid skip, skip and completion.
- Records creator-profile and location clicks.
- Adds a context-menu "不感兴趣" action and removes the item immediately from the visible feed.
- Converts media duration from seed/API seconds to milliseconds for watch-ratio calculation.

## Safety And Privacy

- Public recommendation candidates are filtered by status, visibility, active account and bidirectional blocks before ranking.
- Block filtering is now consistent across public feed, nearby feed, map clusters, place feed and place timeline.
- Answer-protected posts return no description, media, latitude, longitude or geohash before unlock.
- Sensitive place responses clear address/geohash and round coordinates.
- Precise request coordinates participate only in the current score calculation and are not written to recommendation sessions or impressions.
- Client-supplied position/version values are not trusted; the server resolves them from the matching delivery row.
- Redis failure degrades to PostgreSQL/local cache rather than taking the feed down.

## Seed Data Correction

The existing public seed corpus had all 68 visible posts labeled `daily`, making diversity and category feedback impossible to test. Seed updates now produce:

| Type | Public posts |
| --- | ---: |
| travel | 20 |
| daily | 12 |
| activity | 10 |
| restaurant | 10 |
| scenic | 9 |
| school | 7 |

## Verification Evidence

Completed locally on 2026-08-21:

| Check | Result |
| --- | --- |
| Prisma format and client generation | PASS |
| API strict TypeScript lint | PASS |
| All-workspace TypeScript lint | PASS |
| NestJS production build | PASS |
| iOS simulator build with code signing disabled | PASS |
| Existing API smoke suite | PASS |
| Recommendation behavior suite | PASS |
| Fresh database migration from `0001` through recommendation V1 | PASS |
| Recommendation benchmark, 30 requests | p50 25.21 ms, p95 32.83 ms, max 35.74 ms |

Dependency audit also upgraded the existing Next.js, PostCSS, Sharp and NanoID chains to patched versions. `npm audit` still reports three high-severity package entries in the Prisma CLI/configuration toolchain through `deepmerge-ts`; the offered automated fix is a Prisma downgrade from 6.19.3 to 6.12.0, so it was not applied. The affected merge path is not called with user-controlled objects by the Here runtime, but the advisory should be revisited when Prisma publishes a forward fix.

The recommendation behavior suite uses a disposable user and verifies:

- 20-item batch size, no duplicate IDs, explanation and position metadata
- session reuse and auditable delivery rows
- authoritative server position despite a forged client position
- server-derived watch ratio and profile average
- positive completion reinforcement in the next batch
- negative feedback removal and negative-profile update
- recent-delivery filtering
- block isolation across feed, nearby, place, map and timeline
- locked media and coordinate non-disclosure
- automatic cleanup of the disposable user and associated events

## Operational Commands

```bash
npm run lint
npm run build:api
npm --workspace @here/api run smoke
DATABASE_URL=postgresql://postgres:postgres@127.0.0.1:5432/here npm --workspace @here/api run test:recommendation
npm --workspace @here/api run benchmark:recommendation
```

## Remaining Work

1. Production monitoring still needs dashboards for p50/p95 latency, empty/duplicate rate, completion, rapid skip, negative feedback, creator/category coverage and experiment guardrails.
2. V1 derives profiles synchronously on a cache miss. Move rebuilds to a worker when event volume makes the query measurable.
3. Event retention and deletion policy must be finalized before production traffic, including account deletion and privacy export behavior.
4. The app records lifecycle-based watch time; custom player telemetry is needed for precise pause, seek and replay semantics.
5. Offline NDCG/Recall/diversity evaluation and counterfactual experiment analysis require real interaction data.
6. Embedding or collaborative recall should enter only after the V1 baselines expose a concrete coverage or relevance gap.
