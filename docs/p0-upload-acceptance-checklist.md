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
