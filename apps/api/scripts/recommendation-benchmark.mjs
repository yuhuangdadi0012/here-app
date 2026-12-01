import assert from 'node:assert/strict';
import { performance } from 'node:perf_hooks';

const base = process.env.HERE_API_URL ?? 'http://127.0.0.1:3001/api';
const runs = Number(process.env.HERE_RECOMMENDATION_BENCHMARK_RUNS ?? 30);
const p95BudgetMs = Number(process.env.HERE_RECOMMENDATION_P95_BUDGET_MS ?? 1_000);

async function sample() {
  const startedAt = performance.now();
  const response = await fetch(`${base}/posts/feed?limit=20&latitude=31.2304&longitude=121.4737`);
  const body = await response.json();
  assert.ok(response.ok, `feed returned ${response.status}`);
  assert.equal(body.items.length, 20);
  return performance.now() - startedAt;
}

function percentile(values, ratio) {
  const sorted = [...values].sort((left, right) => left - right);
  return sorted[Math.min(sorted.length - 1, Math.ceil(sorted.length * ratio) - 1)];
}

async function main() {
  for (let index = 0; index < 3; index += 1) await sample();
  const measurements = [];
  for (let index = 0; index < runs; index += 5) {
    measurements.push(...await Promise.all(Array.from({ length: Math.min(5, runs - index) }, sample)));
  }
  const result = {
    runs: measurements.length,
    minimumMs: Number(Math.min(...measurements).toFixed(2)),
    p50Ms: Number(percentile(measurements, 0.5).toFixed(2)),
    p95Ms: Number(percentile(measurements, 0.95).toFixed(2)),
    maximumMs: Number(Math.max(...measurements).toFixed(2)),
    budgetMs: p95BudgetMs
  };
  console.log(JSON.stringify(result, null, 2));
  assert.ok(result.p95Ms <= p95BudgetMs, `p95 ${result.p95Ms}ms exceeded ${p95BudgetMs}ms budget`);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
