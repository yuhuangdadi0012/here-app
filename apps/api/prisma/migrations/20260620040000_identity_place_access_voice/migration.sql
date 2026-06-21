ALTER TYPE "PostVisibility" ADD VALUE 'answer_required';

CREATE TYPE "MessageType" AS ENUM ('text', 'post', 'voice', 'emoji');

ALTER TABLE "users"
ADD COLUMN "here_id" TEXT,
ADD COLUMN "interests" TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[];

ALTER TABLE "posts"
ADD COLUMN "access_question" TEXT,
ADD COLUMN "access_answer_hash" TEXT;

ALTER TABLE "messages"
ADD COLUMN "message_type" "MessageType" NOT NULL DEFAULT 'text',
ADD COLUMN "audio_url" TEXT,
ADD COLUMN "audio_duration_ms" INTEGER;

CREATE UNIQUE INDEX "users_here_id_key" ON "users"("here_id");

CREATE TABLE "post_access_grants" (
  "id" UUID NOT NULL,
  "post_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "post_access_grants_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "post_allowed_viewers" (
  "id" UUID NOT NULL,
  "post_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "post_allowed_viewers_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "post_access_grants_post_id_user_id_key" ON "post_access_grants"("post_id", "user_id");
CREATE INDEX "post_access_grants_user_id_idx" ON "post_access_grants"("user_id");
CREATE UNIQUE INDEX "post_allowed_viewers_post_id_user_id_key" ON "post_allowed_viewers"("post_id", "user_id");
CREATE INDEX "post_allowed_viewers_user_id_idx" ON "post_allowed_viewers"("user_id");

ALTER TABLE "post_access_grants" ADD CONSTRAINT "post_access_grants_post_id_fkey" FOREIGN KEY ("post_id") REFERENCES "posts"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "post_access_grants" ADD CONSTRAINT "post_access_grants_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "post_allowed_viewers" ADD CONSTRAINT "post_allowed_viewers_post_id_fkey" FOREIGN KEY ("post_id") REFERENCES "posts"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "post_allowed_viewers" ADD CONSTRAINT "post_allowed_viewers_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
