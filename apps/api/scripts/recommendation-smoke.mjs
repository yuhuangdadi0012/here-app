import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const base = process.env.HERE_API_URL ?? 'http://127.0.0.1:3001/api';
const email = `recommendation-smoke-${Date.now()}@here.local`;
const password = 'HereRec123!';
let userId;

async function request(path, options = {}) {
  const response = await fetch(`${base}${path}`, options);
  const text = await response.text();
  const body = text ? JSON.parse(text) : null;
  assert.ok(response.ok, `${options.method ?? 'GET'} ${path} -> ${response.status}: ${text}`);
  return body;
}

function event(token, post, eventType, extra = {}) {
  return request(`/posts/${post.id}/events`, {
    method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      eventType,
      sessionId: post.recommendation.sessionId,
      recommendationId: post.recommendation.recommendationId,
      feedPosition: 999,
      ...extra
    })
  });
}

async function main() {
  const auth = await request('/auth/register', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, nickname: '推荐验收用户', password })
  });
  userId = auth.user.id;
  await prisma.user.update({
    where: { id: userId },
    data: { country: '中国', city: '上海市', interests: ['旅行', '城市漫步', '摄影'] }
  });
  const token = auth.accessToken;
  const headers = { authorization: `Bearer ${token}` };
  const sessionId = randomUUID();
  const feedPath = `/posts/feed?sessionId=${sessionId}&limit=20&latitude=31.2304&longitude=121.4737`;

  const first = await request(feedPath, { headers });
  assert.equal(first.items.length, 20, 'feed should honor the requested batch size');
  assert.equal(first.sessionId, sessionId, 'server should preserve an unused client session id');
  assert.match(first.algorithmVersion, /^here-rec-/);
  assert.equal(new Set(first.items.map(({ id }) => id)).size, first.items.length, 'a batch must not contain duplicates');
  assert.ok(first.items.every((post, index) => post.recommendation?.position === index), 'each item should carry its server position');
  assert.ok(first.items.every((post) => post.recommendation?.reason), 'each item should include an explanation');

  const positivePost = first.items.find((post) => post.contentType && post.contentType !== 'other') ?? first.items[0];
  await event(token, positivePost, 'exit', { watchTimeMs: 9_000, mediaDurationMs: 10_000 });
  for (let index = 0; index < 4; index += 1) {
    await event(token, positivePost, 'view_complete', { watchTimeMs: 10_000, mediaDurationMs: 10_000, watchRatio: 1 });
  }

  const authoritativeEvent = await prisma.feedEvent.findFirstOrThrow({
    where: { userId, postId: positivePost.id, eventType: 'exit' },
    orderBy: { createdAt: 'desc' }
  });
  assert.equal(authoritativeEvent.feedPosition, positivePost.recommendation.position, 'server should ignore a forged feed position');
  assert.equal(authoritativeEvent.watchRatio, 0.9, 'server should derive watch ratio from trusted numeric fields');
  assert.equal(authoritativeEvent.algorithmVersion, first.algorithmVersion);

  const second = await request(feedPath, { headers });
  assert.ok(!second.items.some(({ id }) => id === positivePost.id), 'the next batch should filter recently delivered and consumed posts');
  const profile = await prisma.recommendationProfile.findUniqueOrThrow({ where: { userId } });
  const shortTerm = profile.shortTerm;
  assert.ok(Number(shortTerm[positivePost.contentType] ?? 0) > 0, 'positive completion events should update short-term interests');
  assert.ok(profile.averageWatchRatio > 0.8, 'watch completion should update the watch profile');

  const personalizedLogs = await prisma.recommendationImpression.findMany({
    where: { recommendationId: second.recommendationId },
    include: { post: { select: { contentType: true } } }
  });
  const sameCategory = personalizedLogs.filter(({ post }) => post.contentType === positivePost.contentType);
  assert.ok(sameCategory.length > 0, 'the next batch should recall another post from the reinforced category');
  assert.ok(sameCategory.some(({ scoreBreakdown }) => Number(scoreBreakdown.interest ?? 0) > 0), 'reinforced category should receive an interest score');

  const negativePost = second.items.find((post) => post.contentType !== positivePost.contentType) ?? second.items[0];
  await event(token, negativePost, 'not_interested');
  const third = await request(feedPath, { headers });
  assert.ok(!third.items.some(({ id }) => id === negativePost.id), 'negative feedback should remove the post from the next batch');
  const updatedProfile = await prisma.recommendationProfile.findUniqueOrThrow({ where: { userId } });
  const negativeSignals = updatedProfile.negativeSignals;
  assert.ok(Number(negativeSignals[negativePost.contentType] ?? 0) > 0, 'negative feedback should update the negative profile');

  const sessions = await prisma.recommendationSession.count({ where: { userId } });
  const logs = await prisma.recommendationImpression.count({ where: { userId } });
  assert.equal(sessions, 1, 'the client session should be reused');
  assert.ok(logs >= 40, 'recommendation batches should be auditable');

  const schoolSearch = await request('/places/search?query=%E5%B9%BF%E5%B7%9E%E5%B8%82%E7%AC%AC%E5%8D%81%E4%B8%89%E4%B8%AD%E5%AD%A6');
  const protectedPosts = await request(`/posts/place/${schoolSearch.items[0].id}?query=1016&sort=hot`, { headers });
  const lockedMemory = protectedPosts.items.find((item) => item.locked === true);
  assert.ok(lockedMemory, 'a fresh user should see the answer-protected memory as locked');
  assert.equal(lockedMemory.mediaAssets.length, 0, 'locked memory must not expose media');
  assert.equal(lockedMemory.latitude, null, 'locked memory must not expose latitude');
  assert.equal(lockedMemory.longitude, null, 'locked memory must not expose longitude');

  const blockedCreatorId = first.items[0].user.id;
  await request(`/safety/blocks/${blockedCreatorId}`, { method: 'POST', headers });
  const afterBlock = await request(`/posts/feed?sessionId=${randomUUID()}&limit=20`, { headers });
  assert.ok(afterBlock.items.every((post) => post.user.id !== blockedCreatorId), 'feed must exclude blocked creators');
  const blockedPlaceId = first.items[0].place?.id;
  if (blockedPlaceId) {
    const placePosts = await request(`/posts/place/${blockedPlaceId}?sort=newest`, { headers });
    assert.ok(placePosts.items.every((post) => post.user.id !== blockedCreatorId), 'place feed must exclude blocked creators');
    const timeline = await request(`/places/${blockedPlaceId}/timeline?range=all`, { headers });
    const timelinePosts = [...timeline.latest, ...timeline.hot, ...timeline.publicHistory];
    assert.ok(timelinePosts.every((post) => post.user.id !== blockedCreatorId), 'place timeline must exclude blocked creators');
  }
  const nearby = await request('/posts/nearby?latitude=31.2304&longitude=121.4737&radiusKm=200&timeRange=all&sort=hot', { headers });
  assert.ok(nearby.items.every((post) => post.user.id !== blockedCreatorId), 'nearby feed must exclude blocked creators');
  const clusters = await request('/posts/map-clusters?north=55&south=15&east=135&west=75&zoom=4&timeRange=all&sort=hot', { headers });
  assert.ok(clusters.items.every((cluster) => cluster.previewPost?.user.id !== blockedCreatorId), 'map previews must exclude blocked creators');
  console.log(JSON.stringify({
    status: 'passed',
    algorithmVersion: first.algorithmVersion,
    variant: first.experimentVariant,
    firstBatch: first.items.length,
    secondBatch: second.items.length,
    thirdBatch: third.items.length,
    reinforcedCategory: positivePost.contentType,
    negativeCategory: negativePost.contentType,
    averageWatchRatio: updatedProfile.averageWatchRatio
  }, null, 2));
}

main().finally(async () => {
  if (userId) await prisma.user.delete({ where: { id: userId } }).catch(() => undefined);
  await prisma.$disconnect();
}).catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
