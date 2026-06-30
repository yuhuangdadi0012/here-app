# TestFlight Beta Test Plan

## Goal

Validate P0 only: map home, location fallback, nearby filters, place detail, publish, upload recovery, privacy/delete refresh, and basic social safety. Do not test P1 features such as trips, yearly memories, or AI video.

## Current Gate

Status: BLOCKED for a useful TestFlight build.

Blockers:

- No physical iPhone acceptance run has been completed.
- Release API base URL is still `http://127.0.0.1:3001/api`; a TestFlight device cannot use that as the backend.
- App icon assets were not found in `apps/ios`.
- Apple Developer account, signing, App Store Connect app record, and privacy policy URL still need confirmation.

## Testers

- 3-5 internal testers first.
- Use at least one recent iPhone Pro, one older supported iPhone, and one device on cellular data.
- Testers should be comfortable reporting exact steps, screenshots, network type, and whether the app was backgrounded.

## Required Flows

| Flow | Required result |
| --- | --- |
| First launch with location allowed | Map opens, user location appears, nearby content loads. |
| First launch with location denied | Manual browse fallback appears; no blank screen. |
| Nearby filters | 100m, 500m, 1km, 5km, 10km update results without freezing. |
| Place detail | Photos, videos, stories, mine, hot, newest, history, empty state, and lock card are understandable. |
| Image upload | Progress appears; success refreshes map, place detail, and profile timeline. |
| Video upload | Short and medium videos show progress and processing; no silent failure. |
| Upload failure | Failure reason appears; retry keeps caption, place, category, privacy, and media. |
| Background upload | Leaving and returning to the app does not silently lose state. |
| Delete content | Deleted post disappears from map, place detail, nearby flow, and profile timeline. |
| Privacy change | Private content does not appear in public feeds; public review path is clear. |

## Feedback Collection

Use one shared issue template:

- Device model and iOS version
- App build number
- Network type
- Steps to reproduce
- Expected result
- Actual result
- Screenshot or screen recording
- Whether retry fixed it

## Blocking Bugs

- Upload silently fails.
- Draft or selected media is lost after upload failure.
- User cannot tell whether upload is still running.
- Successful upload does not refresh map, place detail, or profile.
- Private content appears in public feeds.
- Location denied causes blank or unusable screen.
- App crashes on publish, delete, privacy change, or place detail.

## Acceptable Beta Issues

- Minor copy issues.
- Minor spacing/layout polish.
- Slow but recoverable upload with clear progress.
- Non-critical empty state wording improvements.
