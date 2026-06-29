CREATE TYPE "PostContentType" AS ENUM ('travel', 'daily', 'school', 'company', 'restaurant', 'scenic', 'activity', 'other');

CREATE TYPE "LocationVisibilityMode" AS ENUM ('precise', 'fuzzy', 'hidden');

ALTER TABLE "posts"
ADD COLUMN "content_type" "PostContentType" NOT NULL DEFAULT 'daily',
ADD COLUMN "location_visibility_mode" "LocationVisibilityMode" NOT NULL DEFAULT 'precise',
ADD COLUMN "deleted_at" TIMESTAMP(3);

CREATE INDEX "posts_place_id_status_visibility_shot_at_idx" ON "posts"("place_id", "status", "visibility", "shot_at");
CREATE INDEX "posts_user_id_shot_at_idx" ON "posts"("user_id", "shot_at");
CREATE INDEX "posts_geohash_status_idx" ON "posts"("geohash", "status");

CREATE TABLE "place_collections" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "user_id" UUID NOT NULL,
  "place_id" UUID NOT NULL,
  "type" TEXT NOT NULL DEFAULT 'favorite',
  "note" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "place_collections_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "place_collections_user_id_place_id_type_key" ON "place_collections"("user_id", "place_id", "type");
CREATE INDEX "place_collections_place_id_idx" ON "place_collections"("place_id");

ALTER TABLE "place_collections" ADD CONSTRAINT "place_collections_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "place_collections" ADD CONSTRAINT "place_collections_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE CASCADE ON UPDATE CASCADE;
