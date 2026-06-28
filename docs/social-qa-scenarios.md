# Here social and location QA scenarios

Updated: 2026-06-20

These scenarios validate the intended loop: content is tied to a real time and place, social actions work, and every visible location can lead back to a map.

## Feed and media

1. Log in as `ios-test@here.local` and open Recommended. Expected: full-screen paging content, real photos or playable videos, creator avatar, time, place and right-side interactions.
2. Swipe through at least ten posts. Expected: no blank generated cards, media URLs return 200, each page remains aligned with the fixed header and tab bar.
3. Open Nearby and change radius/time filters. Expected: results and map annotations update without exposing sensitive locations.

## Comments

1. Tap the comment button. Expected: a draggable 72% sheet shows the real count, avatars, comments, replies and like totals.
2. Tap a comment and send a reply. Expected: the input identifies the recipient, the reply is nested under the root comment, and the post count increments.
3. Like and unlike a comment. Expected: heart state and count persist after reloading.
4. Submit an empty comment, a parent from another post, and an invalid UUID. Expected: the client disables empty submission and the API rejects invalid reply targets.

## Locations

1. Tap the place capsule in the immersive feed. Expected: a location sheet opens with a centered map, place hierarchy and all public memories at that place.
2. Tap a search result marker on the Map tab. Expected: the same location sheet opens; markers are controls rather than decorative labels.
3. Tap a media card in the location sheet. Expected: the selected post opens and its comment, creator and share actions remain available.
4. Check profile map, nearby map, publish search and shared posts. Expected: each visible place or media marker has a working navigation action.
5. Change the Map tab distance and time filters. Expected: the map only shows posts inside the chosen radius/time range; it does not fall back to nationwide content when nearby is empty.

## Regression and safety

1. Run the seed twice. Expected: counts remain stable and a previously deleted test account becomes active again.
2. Block a creator. Expected: their posts and comments disappear for the viewer and direct messaging is rejected.
3. Publish at a sensitive place. Expected: public coordinates are rounded and the post is excluded from nearby discovery.
4. Build both iOS Simulator architectures and run API/admin TypeScript checks. Expected: no compile errors or migration drift.
