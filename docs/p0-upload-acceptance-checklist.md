# P0 Upload Acceptance Checklist

This checklist is the release gate for Here photo/video publishing before enabling larger uploads or background resumable upload.

## Current App-Side Gates

- Images are compressed before upload by the iOS client.
- Videos are limited to 100 MB.
- Videos are limited to 5 minutes.
- Failed uploads keep the current draft fields in memory: media, caption, place, content type, privacy, location precision, access question, and selected viewers.
- Failed uploads show the server or network error and expose a retry button.
- Uploading shows progress and a weak-network hint.
- Video uploads enter a visible processing state after the binary upload succeeds.

## Required Manual Pressure Tests

| Scenario | Test data | Expected result | Ship gate |
| --- | --- | --- | --- |
| Small image upload | 1 compressed image under 5 MB | Progress reaches 100%, post appears on map/place/profile | Must pass |
| Multi-image equivalent | Publish 3 separate image posts in a row | No stale draft, each post refreshes map/place/profile | Must pass |
| Short video upload | MP4 under 30 seconds and under 30 MB | Progress, success, processing state, refresh after publish | Must pass |
| Medium video upload | MP4 1-3 minutes and under 80 MB | Progress remains responsive, retry available on failure | Must pass |
| Large video limit | MP4 over 100 MB or over 5 minutes | Client rejects before upload with clear message | Must pass |
| Weak network upload | Network Link Conditioner: 3G or high latency | Page remains responsive, progress or waiting hint visible | Must pass before broader beta |
| Background during upload | Start video upload, send app to background, return | Draft/progress/error state is understandable; no silent data loss | Must pass before broader beta |
| Network interruption | Disable network mid-upload | Failure reason shown, retry keeps draft | Must pass |
| Retry after failure | Re-enable network and tap retry | Upload resumes as a new attempt with same draft values | Must pass |
| Post-publish refresh | Open map, place detail, and profile after success | New post appears without restarting app | Must pass |

## Background / Resumable Upload Decision

- Keep the current single-request upload for P0 if the manual pressure tests above pass on real devices.
- Implement resumable/background upload before broad beta if any medium video or background/interruption test loses draft state, silently fails, or requires app restart to recover.
- Minimal resumable upload must include persisted upload task state, retry, progress, draft recovery, and server-side chunk/session support.

## Device Acceptance Run - 2026-06-30

Device check: `xcrun xctrace list devices` showed only the Mac and iOS simulators. No physical iPhone was connected, so real network, background, and large media behavior cannot be honestly marked PASS.

| Area | Status | Evidence / next action |
| --- | --- | --- |
| Small image upload | NEEDS_DEVICE_CONFIRMATION | Must run on a physical iPhone with the production API URL. Simulator UI tests cover publish entry and draft protection only. |
| Multi-image upload | NEEDS_DEVICE_CONFIRMATION | Run three separate image posts in a row and verify no duplicate post or stale draft. |
| Short video upload | NEEDS_DEVICE_CONFIRMATION | Current client shows progress and processing state, but a real file upload must be checked on-device. |
| Medium video upload | NEEDS_DEVICE_CONFIRMATION | Run a 1-3 minute MP4 under 100 MB on Wi-Fi and cellular. |
| Large video limit | PASS | Client blocks videos over 100 MB or over 5 minutes before upload. |
| Weak network upload | NEEDS_DEVICE_CONFIRMATION | Requires Network Link Conditioner or real poor network. |
| Background during upload | NEEDS_DEVICE_CONFIRMATION | Requires physical device behavior; simulator is not enough for release confidence. |
| Network interruption | NEEDS_DEVICE_CONFIRMATION | Must disable network mid-upload on device and verify retry keeps the draft. |
| Delete and privacy refresh | NEEDS_DEVICE_CONFIRMATION | API and UI entry are covered; real end-to-end refresh must be checked against production-like data. |
| Place detail sections | PASS | UI test covers sections and empty state; real media rendering still needs device smoke. |

Decision: do not implement resumable/background upload yet because no device failure was reproduced. Block broader TestFlight until the NEEDS_DEVICE_CONFIRMATION rows are run. If any critical upload row fails, implement the minimal upload task queue before beta.
