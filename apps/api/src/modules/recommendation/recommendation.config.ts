import { ConfigService } from '@nestjs/config';

export type RecommendationConfig = {
  algorithmVersion: string;
  candidateLimit: number;
  explorationRate: number;
  profileCacheSeconds: number;
  seenWindowHours: number;
  maxCreatorPerBatch: number;
  weights: {
    interest: number;
    watchQuality: number;
    creator: number;
    social: number;
    location: number;
    freshness: number;
    engagement: number;
    exploration: number;
    negative: number;
  };
};

function numberSetting(config: ConfigService, key: string, fallback: number, minimum: number, maximum: number) {
  const value = Number(config.get<string>(key));
  return Number.isFinite(value) ? Math.min(maximum, Math.max(minimum, value)) : fallback;
}

export function recommendationConfig(config: ConfigService): RecommendationConfig {
  return {
    algorithmVersion: config.get<string>('RECOMMENDATION_ALGORITHM_VERSION')?.trim() || 'here-rec-v1',
    candidateLimit: Math.round(numberSetting(config, 'RECOMMENDATION_CANDIDATE_LIMIT', 300, 100, 1_000)),
    explorationRate: numberSetting(config, 'RECOMMENDATION_EXPLORATION_RATE', 0.1, 0, 0.4),
    profileCacheSeconds: Math.round(numberSetting(config, 'RECOMMENDATION_PROFILE_CACHE_SECONDS', 120, 10, 3_600)),
    seenWindowHours: Math.round(numberSetting(config, 'RECOMMENDATION_SEEN_WINDOW_HOURS', 24, 1, 168)),
    maxCreatorPerBatch: Math.round(numberSetting(config, 'RECOMMENDATION_MAX_CREATOR_PER_BATCH', 2, 1, 6)),
    weights: {
      interest: numberSetting(config, 'RECOMMENDATION_WEIGHT_INTEREST', 0.24, 0, 1),
      watchQuality: numberSetting(config, 'RECOMMENDATION_WEIGHT_WATCH_QUALITY', 0.23, 0, 1),
      creator: numberSetting(config, 'RECOMMENDATION_WEIGHT_CREATOR', 0.11, 0, 1),
      social: numberSetting(config, 'RECOMMENDATION_WEIGHT_SOCIAL', 0.1, 0, 1),
      location: numberSetting(config, 'RECOMMENDATION_WEIGHT_LOCATION', 0.1, 0, 1),
      freshness: numberSetting(config, 'RECOMMENDATION_WEIGHT_FRESHNESS', 0.09, 0, 1),
      engagement: numberSetting(config, 'RECOMMENDATION_WEIGHT_ENGAGEMENT', 0.08, 0, 1),
      exploration: numberSetting(config, 'RECOMMENDATION_WEIGHT_EXPLORATION', 0.05, 0, 1),
      negative: numberSetting(config, 'RECOMMENDATION_WEIGHT_NEGATIVE', 0.32, 0, 1)
    }
  };
}
