# UI/UX Optimization Plan

## Product Navigation Principle

Here should feel like a map with living memories, not a video app that also has a map. The first screen should answer:

- Where am I?
- What happened nearby?
- What happened here before?
- What have I left here?
- Who else has public memories here?

## First Launch

- Open on map.
- Ask for location with clear copy: "用于发现附近公开内容和把你的回忆留在正确地点。默认不会公开实时位置。"
- Provide three choices: allow precise location, continue with city/search, learn privacy controls.
- If location is denied, show search and city-level fallback, not silent Shanghai fallback.

## Map Home

- Show current place name at top.
- Show clustered nearby memory points.
- Tap marker: preview card with media, place, time, heat, and actions.
- Tap cluster: zoom in.
- Toggle layers: standard/satellite, nearby/new/hot/history, public/my/following.
- Keep bottom tab translucent over the map.

## Place Detail

Recommended structure:

- Header: place name, address, collect/share, distance.
- Map preview.
- Tabs: 时间轴, 热门, 最新, 照片, 视频, 到过的人, 我的记忆.
- Filters: today, this week, this month, year, all.
- Layout switch: grid and immersive feed.
- Locked content: show blurred/locked card with question prompt.

## Publish

Use a staged bottom sheet:

1. Choose media.
2. Choose place: current nearby POIs, map tap, search.
3. Choose time and category.
4. Choose location precision: precise, fuzzy nearby, hidden from public map.
5. Choose visibility: only me, friends, selected friends, answer required, public review.
6. Upload with progress and retry.

## Profile

- Keep profile card translucent and compact.
- Align avatar, name, ID, stats, and bio in a fixed grid.
- Make stats tappable with direct chat/follow actions.
- Personal map should support year/city/country/type filters.
- Public profile should always expose follow, message, report, block where allowed.

## Feed

- Recommended feed can stay Douyin-like, but should always keep place/time visible.
- Interaction rail should remain on the side.
- Comments should support avatar to profile, report, reply, like, and later emoji/sticker.
- Nearby and following should preserve two modes: map/list or feed/list.

## Empty, Slow, Error States

- No location: explain and offer search.
- No nearby content: suggest increasing distance or opening hot places.
- No posts: guide user to leave first memory.
- Upload failed: keep draft, allow retry.
- Slow network: skeleton cards and low-res thumbnails.

## Accessibility And Mobile Ergonomics

- Minimum tappable area: 44pt.
- Keep map controls below Dynamic Island and away from side hardware/safe areas.
- Use Chinese labels for all accessibility hints.
- Avoid tiny text over busy map regions; use material backgrounds.
- One-handed flows: key actions near bottom, dangerous actions behind confirmation.
