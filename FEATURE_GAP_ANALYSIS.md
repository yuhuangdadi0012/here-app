# Feature Gap Analysis

## P0 Must Ship Before Wider Beta

| Gap | Current State | Risk | Required Upgrade |
|---|---|---|---|
| Map-first entry | App defaults to feed | Product positioning mismatch | Default to map and keep feed as one tab/channel |
| Permission fallback | Denied location has weak UI | Users feel broken or unsafe | Add permission explanation, manual city/search fallback, and "continue without precise location" |
| Map clustering | Partial, mostly profile map | Marker crowding/performance | Add cluster model for home/nearby/place maps |
| Place timeline | Place page lists posts only | Core "此刻与回忆" not obvious | Add time buckets and timeline endpoint |
| Publish category | Post type is media only | Recommendation and search too weak | Add content category enum and UI selector |
| Precise/fuzzy location | Server only fuzzes sensitive places | User lacks control | Add per-post precise/fuzzy/hidden selector |
| Delete/modify privacy | Not exposed | App Store/user trust risk | Add APIs and iOS actions |
| Nearby filters | 1/10/50/500km | Does not match product requirement | Add 100m/500m/1km/5km/10km plus sort |
| Upload resilience | Multipart direct upload | Large video failure risk | Show progress, retry, and later resumable upload |
| QA coverage | Smoke covers many APIs | UI flows still manual | Add smoke paths for privacy mutation/timeline and simulator QA checklist |

## P1 Strong Differentiators

| Feature | Why It Matters | Suggested Direction |
|---|---|---|
| Trip mode | Competes with Polarsteps/FindPenguins | Create trips with start/end, route, posts, participants |
| Joint trip | Social retention | Invite friends, shared route, private personal items |
| Monthly/yearly memories | Turns utility into emotion | Generate city/place/year recaps |
| Place collections | Planning and memory organization | Want to go, visited, favorites, school/company/home memories |
| Heat areas | Discover high-activity places | Aggregated public activity, never individual real-time location |
| Public user map actions | Social graph growth | Message/follow/report/block from every profile entry point |

## P2 Platform And Business Expansion

| Feature | Why Later | Architecture Preparation |
|---|---|---|
| AI travel videos | Needs stable media/trips first | Keep route/media metadata clean |
| Printed albums | Needs high retention and export-ready media | Add export jobs and high-res storage policy |
| Merchant place pages | Requires moderation/verification | Add place ownership later |
| Web/SEO place pages | Needs public content policy | Keep public slugs and moderation status |
| Paid privacy/storage | Requires trust first | Add feature flags and subscription-ready schema later |
| Multi-language | Launching China first | Keep UI strings centralized over time |

## Differentiation

Here should not be "another travel tracker" or "another short video feed." The defensible wedge is:

- Every place has a living memory layer.
- Every memory has time, location, media, privacy, and social context.
- Users can move between "此刻" and "回忆": nearby now, historical here, my past here, and others' public stories here.
- Schools, companies, restaurants, neighborhoods, landmarks, and travel routes all use the same place-memory model.
