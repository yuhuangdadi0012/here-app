import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const base = process.env.HERE_API_URL ?? 'http://127.0.0.1:3001/api';
const email = process.env.HERE_SMOKE_EMAIL ?? 'ios-test@here.local';
const password = process.env.HERE_SMOKE_PASSWORD ?? 'HereTest123!';
const friendId = process.env.HERE_SMOKE_FRIEND_ID ?? '30000000-0000-4000-8000-000000000002';

const png1x1 = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMB/az3A3kAAAAASUVORK5CYII=',
  'base64'
);

async function request(path, options = {}) {
  const response = await fetch(`${base}${path}`, options);
  const text = await response.text();
  const body = text ? JSON.parse(text) : null;
  assert.ok(response.ok, `${options.method ?? 'GET'} ${path} -> ${response.status}: ${text}`);
  return body;
}

async function main() {
  const health = await request('/health');
  assert.equal(health.status, 'ok');

  const auth = await request('/auth/login', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password })
  });
  const token = auth.accessToken;
  const headers = { authorization: `Bearer ${token}` };
  assert.ok(token);

  const feed = await request('/posts/feed', { headers });
  assert.ok(feed.items.length > 0, 'public feed should have seeded posts');
  const post = feed.items.find((item) => item.user.id !== auth.user.id) ?? feed.items[0];

  const places = await request('/places/search?query=%E5%B9%BF%E5%B7%9E%E5%B8%82%E7%AC%AC%E5%8D%81%E4%B8%89%E4%B8%AD%E5%AD%A6');
  assert.ok(places.items.length > 0, 'school search should return results');
  const school = places.items[0];

  const placePosts = await request(`/posts/place/${school.id}?query=1016&sort=hot`, { headers });
  assert.ok(placePosts.items.length > 0, 'place keyword search should return seeded memories');

  const timeline = await request(`/places/${school.id}/timeline?range=all`, { headers });
  assert.ok(timeline.buckets.all > 0, 'place timeline should return bucket counts');
  assert.ok(Array.isArray(timeline.latest), 'place timeline should return latest posts');
  assert.equal(typeof timeline.relationships.favorite, 'boolean');
  assert.equal(typeof timeline.relationships.wantToGo, 'boolean');
  assert.equal(typeof timeline.relationships.visited, 'boolean');

  const collectionA = await request(`/places/${school.id}/collection`, { method: 'POST', headers });
  assert.equal(typeof collectionA.collected, 'boolean');
  assert.equal(collectionA.type, 'favorite');
  const collectionB = await request(`/places/${school.id}/collection`, { method: 'POST', headers });
  assert.notEqual(collectionA.collected, collectionB.collected, 'place collection should toggle');

  const initialWantToGo = timeline.relationships.wantToGo;
  const initialVisited = timeline.relationships.visitedManually ?? false;
  let wantToGo = await request(`/places/${school.id}/collection?type=want_to_go`, { method: 'POST', headers });
  if (!wantToGo.active) {
    wantToGo = await request(`/places/${school.id}/collection?type=want_to_go`, { method: 'POST', headers });
  }
  assert.equal(wantToGo.type, 'want_to_go');
  assert.equal(wantToGo.active, true);

  let visited = await request(`/places/${school.id}/collection?type=visited`, { method: 'POST', headers });
  if (!visited.active) {
    visited = await request(`/places/${school.id}/collection?type=visited`, { method: 'POST', headers });
  }
  assert.equal(visited.type, 'visited');
  assert.equal(visited.active, true);

  const library = await request('/places/me/library', { headers });
  assert.ok(Array.isArray(library.items), 'private place library should return items');
  const librarySchool = library.items.find((item) => item.place.id === school.id);
  assert.equal(librarySchool?.states.wantToGo, true, 'private place library should include want-to-go state');
  assert.equal(librarySchool?.states.visited, true, 'private place library should include visited state');
  assert.ok(library.counts.wantToGo > 0);
  assert.ok(library.counts.visited > 0);

  const memories = await request('/places/me/memories', { headers });
  assert.ok(memories.generatedAt, 'memory digest should include generation time');
  assert.ok(Array.isArray(memories.onThisDay));
  assert.ok(Array.isArray(memories.thisMonth));
  assert.ok(Array.isArray(memories.years));

  if (wantToGo.active !== initialWantToGo) {
    await request(`/places/${school.id}/collection?type=want_to_go`, { method: 'POST', headers });
  }
  if (visited.active !== initialVisited) {
    await request(`/places/${school.id}/collection?type=visited`, { method: 'POST', headers });
  }

  const nearby = await request('/posts/nearby?latitude=23.1258&longitude=113.2729&radiusKm=10&timeRange=all', { headers });
  assert.ok(nearby.items.every((item) => item.distanceMeters <= 10_000), 'nearby must respect radius');

  const mapClusters = await request('/posts/map-clusters?north=24&south=22&east=114&west=112&zoom=9&timeRange=all&sort=hot', { headers });
  assert.ok(mapClusters.items.length > 0, 'map clusters should return viewport clusters');
  assert.ok(mapClusters.items[0].gridId, 'cluster should include grid id');
  assert.ok(mapClusters.items[0].count > 0, 'cluster should include count');
  assert.ok(mapClusters.items[0].latitude && mapClusters.items[0].longitude, 'cluster should include center coordinate');
  assert.ok(mapClusters.items[0].previewMedia || mapClusters.items[0].previewPost, 'cluster should include preview content');

  const customBody = {
    name: `Here smoke ${new Date().toISOString().slice(0, 10)}`,
    type: 'custom',
    latitude: 23.1266,
    longitude: 113.2738,
    address: 'smoke test point'
  };
  const customA = await request('/places/custom', json('POST', token, customBody));
  const customB = await request('/places/custom', json('POST', token, customBody));
  assert.equal(customA.id, customB.id, 'duplicate custom place should be reused');

  const form = new FormData();
  form.append('publishRequestId', randomUUID());
  form.append('type', 'photo');
  form.append('placeId', customA.id);
  form.append('description', 'Here smoke private memory');
  form.append('visibility', 'private');
  form.append('contentType', 'daily');
  form.append('locationVisibilityMode', 'fuzzy');
  form.append('shotAt', new Date().toISOString());
  form.append('media', new Blob([png1x1], { type: 'image/png' }), 'smoke.png');
  const created = await request('/posts', { method: 'POST', headers, body: form });
  assert.equal(created.visibility, 'private');
  assert.equal(created.contentType, 'daily');
  assert.equal(created.locationVisibilityMode, 'fuzzy');
  const retried = await request('/posts', { method: 'POST', headers, body: form });
  assert.equal(retried.id, created.id, 'repeat publishing should return the original post');
  const mediaLink = new URL(created.mediaAssets[0].originalUrl, base);
  assert.equal((await fetch(mediaLink)).status, 200, 'owner-issued media link should work');

  const publicReview = await request(`/posts/${created.id}/privacy`, json('PATCH', token, {
    visibility: 'public',
    locationVisibilityMode: 'fuzzy'
  }));
  assert.equal(publicReview.status, 'pending_review', 'public privacy change should require review');
  const privateAgain = await request(`/posts/${created.id}/privacy`, json('PATCH', token, {
    visibility: 'private',
    locationVisibilityMode: 'hidden'
  }));
  assert.equal(privateAgain.visibility, 'private');
  assert.equal(privateAgain.locationVisibilityMode, 'hidden');
  const deletedPost = await request(`/posts/${created.id}`, { method: 'DELETE', headers });
  assert.equal(deletedPost.deleted, true);
  assert.equal((await fetch(mediaLink)).status, 404, 'old media link must stop working after delete');

  const likeA = await request(`/posts/${post.id}/like`, { method: 'POST', headers });
  const likeB = await request(`/posts/${post.id}/like`, { method: 'POST', headers });
  assert.notEqual(likeA.liked, likeB.liked, 'like should toggle');
  const likeOn = likeB.liked ? likeB : await request(`/posts/${post.id}/like`, { method: 'POST', headers });
  assert.equal(likeOn.liked, true);
  const likedPlace = await request(`/posts/place/${post.place.id}?sort=newest`, { headers });
  assert.equal(likedPlace.items.find((item) => item.id === post.id)?.liked, true, 'post collections should return viewer liked state');

  const comment = await request(`/posts/${post.id}/comments`, json('POST', token, { text: 'Here smoke comment' }));
  const commentLike = await request(`/posts/comments/${comment.id}/like`, { method: 'POST', headers });
  assert.equal(commentLike.liked, true);
  const commentsAfterLike = await request(`/posts/${post.id}/comments`, { headers });
  const persistedComment = commentsAfterLike.items.find((item) => item.id === comment.id);
  assert.equal(persistedComment?.liked, true, 'comment liked state should persist after reload');

  const report = await request('/safety/reports', json('POST', token, {
    targetType: 'comment',
    targetId: comment.id,
    reason: 'smoke test report'
  }));
  assert.ok(report.id);
  const blockedUsers = await request('/safety/blocks', { headers });
  assert.ok(Array.isArray(blockedUsers.items), 'blocked users should be readable from settings');

  const conversation = await request(`/messages/direct/${friendId}`, { method: 'POST', headers });
  const message = await request(`/messages/conversations/${conversation.id}`, json('POST', token, { text: 'Here smoke message' }));
  assert.equal(message.text, 'Here smoke message');
  const conversations = await request('/messages/conversations', { headers });
  assert.ok(conversations.items.some((item) => item.id === conversation.id), 'direct conversation should appear in inbox');

  const voice = new FormData();
  voice.append('durationMs', '1000');
  voice.append('audio', new Blob([Buffer.from('here-smoke-audio')], { type: 'audio/mp4' }), 'voice.m4a');
  const voiceMessage = await request(`/messages/conversations/${conversation.id}/voice`, { method: 'POST', headers, body: voice });
  assert.equal(voiceMessage.messageType, 'voice');

  const notifications = await request('/notifications', { headers });
  assert.ok(Array.isArray(notifications.items));

  console.log('Here API smoke passed');
}

function json(method, token, body) {
  return {
    method,
    headers: {
      authorization: `Bearer ${token}`,
      'content-type': 'application/json'
    },
    body: JSON.stringify(body)
  };
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
