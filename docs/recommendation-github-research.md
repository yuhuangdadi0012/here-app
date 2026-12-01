# Here Recommendation GitHub Research

Research date: 2026-08-21

## Scope

This review evaluates open-source recommendation, feature-store, and vector-retrieval projects against Here's current shape: an Apple-first China launch, a NestJS/PostgreSQL/Redis API, 111 seeded posts, and a location-memory feed. Repository metadata and README files were inspected through the GitHub CLI. No third-party source code was copied into Here.

The decision criterion is not "largest model wins." Here needs observable behavior collection, safe candidate filtering, session adaptation, explainable ranking, and an upgrade path that does not impose GPU or distributed-serving operations before the data volume warrants them.

## Repository Snapshot

Stars, forks, open issues, and push dates are a point-in-time snapshot and will drift.

| Repository | Stars | Forks | Open issues | Last push | License | Relevant idea | Here decision |
| --- | ---: | ---: | ---: | --- | --- | --- | --- |
| [recommenders-team/recommenders](https://github.com/recommenders-team/recommenders) | 21,863 | 3,319 | 176 | 2026-08-20 | MIT | Data preparation, offline evaluation, model selection, operationalization | Adopt its evaluation discipline in V2; do not add its Python stack to V1 |
| [bytedance/monolith](https://github.com/bytedance/monolith) | 9,300 | 718 | 22 | 2025-10-13 | Apache-2.0 | Collision-free embeddings and real-time training | Architecture reference only; repository is archived and its TensorFlow/Bazel footprint is disproportionate |
| [meta-pytorch/torchrec](https://github.com/meta-pytorch/torchrec) | 2,598 | 681 | 271 | 2026-08-21 | BSD-3-Clause | Sharded embeddings, distributed training, inference optimization | Defer until model and embedding scale require multiple accelerators |
| [tensorflow/recommenders](https://github.com/tensorflow/recommenders) | 2,026 | 299 | 280 | 2026-07-08 | Apache-2.0 | Retrieval/ranking tasks and end-to-end training workflow | Candidate for future two-tower experiments, not the online V1 runtime |
| [RUCAIBox/RecBole](https://github.com/RUCAIBox/RecBole) | 4,530 | 747 | 357 | 2025-02-24 | MIT | Unified datasets, 94 algorithms, standard evaluation protocols | Strong offline benchmark harness for V2 model comparison |
| [shenweichen/DeepCTR](https://github.com/shenweichen/DeepCTR) | 8,046 | 2,221 | 62 | 2026-07-02 | Apache-2.0 | Configurable CTR ranking models and feature interactions | Future ranking-model reference after Here has reliable labels and enough traffic |
| [alibaba/EasyRec](https://github.com/alibaba/EasyRec) | 2,355 | 384 | 40 | 2026-04-15 | Apache-2.0 | Explicit matching, ranking, multi-task separation and online training | Adopt the staged vocabulary and configuration mindset; defer framework adoption |
| [NVIDIA-Merlin/Transformers4Rec](https://github.com/NVIDIA-Merlin/Transformers4Rec) | 1,280 | 165 | 107 | 2026-07-31 | Apache-2.0 | Session sequences, temporal dynamics, and interest drift | Session/event schema informed V1; transformer training belongs to a later phase |
| [feast-dev/feast](https://github.com/feast-dev/feast) | 7,224 | 1,409 | 395 | 2026-08-21 | Apache-2.0 | Point-in-time correctness and online/offline feature consistency | Use its principles when an offline trainer exists; a feature-store service is premature now |
| [facebookresearch/faiss](https://github.com/facebookresearch/faiss) | 40,784 | 4,499 | 287 | 2026-08-19 | MIT | Exact/approximate dense-vector similarity and index trade-offs | Future semantic recall reference; no current need for an external vector process |
| [pgvector/pgvector](https://github.com/pgvector/pgvector) | 22,688 | 1,295 | 13 | 2026-08-20 | PostgreSQL | Vector search beside transactional data with SQL filtering | Preferred first vector option for Here V2 because PostgreSQL is already authoritative |
| [milvus-io/milvus](https://github.com/milvus-io/milvus) | 45,726 | 4,191 | 1,321 | 2026-08-21 | Apache-2.0 | Distributed ANN over very large vector collections | Defer; operational and scale profile is far beyond the current corpus |
| [qdrant/qdrant](https://github.com/qdrant/qdrant) | 34,110 | 2,600 | 696 | 2026-08-21 | Apache-2.0 | Vector search with payload filtering and service APIs | Reconsider only if pgvector cannot meet future latency or filtering needs |
| [vespa-engine/vespa](https://github.com/vespa-engine/vespa) | 7,056 | 735 | 253 | 2026-08-21 | Apache-2.0 | Retrieval, model inference and continuously changing serving under 100 ms | Valuable serving architecture reference; a separate platform is premature for Here |
| [benfred/implicit](https://github.com/benfred/implicit) | 3,814 | 630 | 97 | 2026-05-08 | MIT | ALS, BPR and nearest-neighbor methods for implicit feedback | Best low-complexity first ML baseline once Here has enough user-item interactions |

## Adopted Patterns

1. **Separate retrieval, ranking, and re-ranking.** V1 exposes multiple recall sources even though they operate over one bounded PostgreSQL candidate pool. This keeps interfaces ready for future collaborative or vector recall.
2. **Treat the session as first-class.** Current-session actions receive stronger time decay and affect the next request after cache invalidation.
3. **Model implicit feedback carefully.** Watch completion, replay, share, comment, location click, rapid skip, hide, block and report have different weights; an impression is not treated as positive intent.
4. **Keep training/serving evidence auditable.** Each delivered batch stores algorithm version, experiment variant, source list, explanation and score breakdown.
5. **Prefer PostgreSQL before a new platform.** Here can add `pgvector` later while preserving privacy, visibility and location filters in the same query boundary.

## Rejected for V1

- GPU embeddings, transformers and distributed parameter servers: insufficient interaction volume and high operational cost.
- A separate vector database: no embeddings exist yet and the corpus is only 111 seed posts.
- A standalone feature store: PostgreSQL plus a short Redis cache is adequate while features are computed from hundreds, not billions, of events.
- End-to-end learned ranking: current labels are mostly seed counters. Training now would create an impressive-looking model around synthetic bias.
- Copying external implementations: V1 uses original TypeScript ranking logic and only adopts general architectural lessons.

## Recommended V2 Sequence

1. Accumulate consented production events and establish 7-day/30-day retention, completion, negative-feedback and diversity baselines.
2. Export point-in-time-correct user-item interactions and compare popularity, BM25/content, `implicit` ALS/BPR and RecBole baselines offline.
3. Add post text/image embeddings in PostgreSQL with `pgvector`; keep visibility, block and sensitive-location filters before vector scoring.
4. Introduce a learned ranker only after label quality, counterfactual exploration data and rollback metrics are credible.
5. Consider a dedicated vector/feature/serving platform only when measured p95 latency, corpus size or training-serving skew justifies it.
