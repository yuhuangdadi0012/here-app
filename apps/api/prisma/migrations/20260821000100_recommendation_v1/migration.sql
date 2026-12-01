ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'video_start';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'play';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'pause';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'resume';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'seek';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'exit';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'replay';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'watch_progress';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'rapid_skip';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'skip';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'not_interested';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'hide';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'block_creator';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'report';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'favorite';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'follow';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'creator_profile_visit';
ALTER TYPE "FeedEventType" ADD VALUE IF NOT EXISTS 'location_click';

ALTER TABLE "feed_events"
  ADD COLUMN "session_id" UUID,
  ADD COLUMN "recommendation_id" UUID,
  ADD COLUMN "feed_position" INTEGER,
  ADD COLUMN "watch_time_ms" INTEGER,
  ADD COLUMN "media_duration_ms" INTEGER,
  ADD COLUMN "watch_ratio" DOUBLE PRECISION,
  ADD COLUMN "algorithm_version" TEXT;

CREATE TABLE "recommendation_sessions" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "user_id" UUID NOT NULL,
  "algorithm_version" TEXT NOT NULL,
  "experiment_variant" TEXT NOT NULL,
  "started_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "last_activity_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "ended_at" TIMESTAMP(3),
  CONSTRAINT "recommendation_sessions_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "recommendation_impressions" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "recommendation_id" UUID NOT NULL,
  "session_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "post_id" UUID NOT NULL,
  "position" INTEGER NOT NULL,
  "recall_sources" TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  "primary_reason" TEXT NOT NULL,
  "score" DOUBLE PRECISION NOT NULL,
  "score_breakdown" JSONB NOT NULL,
  "algorithm_version" TEXT NOT NULL,
  "experiment_variant" TEXT NOT NULL,
  "is_exploration" BOOLEAN NOT NULL DEFAULT false,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "recommendation_impressions_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "recommendation_profiles" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "user_id" UUID NOT NULL,
  "short_term" JSONB NOT NULL,
  "medium_term" JSONB NOT NULL,
  "long_term" JSONB NOT NULL,
  "negative_signals" JSONB NOT NULL,
  "creator_affinities" JSONB NOT NULL,
  "location_affinities" JSONB NOT NULL,
  "average_watch_ratio" DOUBLE PRECISION NOT NULL DEFAULT 0,
  "event_count" INTEGER NOT NULL DEFAULT 0,
  "updated_at" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "recommendation_profiles_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "feed_events_user_id_event_type_created_at_idx" ON "feed_events"("user_id", "event_type", "created_at");
CREATE INDEX "feed_events_session_id_created_at_idx" ON "feed_events"("session_id", "created_at");
CREATE INDEX "feed_events_recommendation_id_idx" ON "feed_events"("recommendation_id");
CREATE INDEX "recommendation_sessions_user_id_started_at_idx" ON "recommendation_sessions"("user_id", "started_at");
CREATE UNIQUE INDEX "recommendation_impressions_recommendation_id_post_id_key" ON "recommendation_impressions"("recommendation_id", "post_id");
CREATE INDEX "recommendation_impressions_user_id_created_at_idx" ON "recommendation_impressions"("user_id", "created_at");
CREATE INDEX "recommendation_impressions_session_id_position_idx" ON "recommendation_impressions"("session_id", "position");
CREATE INDEX "recommendation_impressions_post_id_created_at_idx" ON "recommendation_impressions"("post_id", "created_at");
CREATE UNIQUE INDEX "recommendation_profiles_user_id_key" ON "recommendation_profiles"("user_id");

ALTER TABLE "feed_events" ADD CONSTRAINT "feed_events_session_id_fkey" FOREIGN KEY ("session_id") REFERENCES "recommendation_sessions"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "recommendation_sessions" ADD CONSTRAINT "recommendation_sessions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "recommendation_impressions" ADD CONSTRAINT "recommendation_impressions_session_id_fkey" FOREIGN KEY ("session_id") REFERENCES "recommendation_sessions"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "recommendation_impressions" ADD CONSTRAINT "recommendation_impressions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "recommendation_impressions" ADD CONSTRAINT "recommendation_impressions_post_id_fkey" FOREIGN KEY ("post_id") REFERENCES "posts"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "recommendation_profiles" ADD CONSTRAINT "recommendation_profiles_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
