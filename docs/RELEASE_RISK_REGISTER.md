# Release Risk Register

| Risk | Status | Impact | Mitigation |
| --- | --- | --- | --- |
| Upload stability on real devices | NEEDS_DEVICE_CONFIRMATION | Could block all content creation. | Run the P0 upload acceptance checklist on physical iPhones before TestFlight. |
| Background / interrupted upload | NEEDS_DEVICE_CONFIRMATION | Silent loss would break trust. | Keep 100 MB / 5 minute cap; implement minimal upload task queue if any device test fails. |
| Release API URL | BLOCKED | TestFlight build cannot talk to local `127.0.0.1`. | Set a production or staging HTTPS API URL before archiving. |
| App icon assets | BLOCKED | App Store Connect upload can fail or look unfinished. | Add `AppIcon` asset catalog before TestFlight. |
| Apple signing and account | BLOCKED | Cannot distribute TestFlight builds. | Confirm Apple Developer Program, team, bundle ID, certificates, and App Store Connect record. |
| Privacy policy URL | BLOCKED | Required for external beta and launch review. | Publish privacy policy and add it to App Store Connect. |
| Location privacy | WATCH | Exposing precise locations would be severe. | Default private, support fuzzy location, hide sensitive locations from nearby discovery. |
| Map performance | WATCH | Too many markers can make the app feel broken. | Use server grid clusters and debounced cancellable map refresh. |
| Content refresh consistency | WATCH | Users may think upload/delete failed. | Keep `notifyContentChanged()` as the single refresh trigger; device-test all tabs. |
| Video processing | WATCH | Users may expect instant playback. | Keep clear processing copy and verify backend transcoding/R2 queue before wider beta. |
| Permission denied experience | WATCH | First-run drop-off. | Keep manual browse fallback and clear permission copy. |
| Reporting and blocking | WATCH | Safety gaps hurt beta trust. | Existing report/block APIs and UI must be included in tester checklist. |
