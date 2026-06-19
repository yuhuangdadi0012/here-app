CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS postgis;

CREATE TYPE "UserDefaultPrivacy" AS ENUM ('private', 'friends', 'public');
CREATE TYPE "UserStatus" AS ENUM ('active', 'banned', 'deleted');
CREATE TYPE "PostType" AS ENUM ('photo', 'video', 'album');
CREATE TYPE "PostVisibility" AS ENUM ('private', 'friends', 'selected_friends', 'same_place', 'public');
CREATE TYPE "PostStatus" AS ENUM ('draft', 'pending_review', 'published', 'rejected', 'hidden', 'deleted');
CREATE TYPE "MediaType" AS ENUM ('image', 'video');
CREATE TYPE "MediaStatus" AS ENUM ('uploaded', 'processing', 'ready', 'failed', 'deleted');
CREATE TYPE "PlaceType" AS ENUM ('country', 'province', 'city', 'district', 'town', 'street', 'building', 'school', 'restaurant', 'scenic_spot', 'custom');

CREATE TABLE "users" (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "phone" TEXT UNIQUE,
  "email" TEXT UNIQUE,
  "password_hash" TEXT,
  "nickname" TEXT NOT NULL,
  "avatar_url" TEXT,
  "bio" TEXT,
  "gender" TEXT,
  "birthday" TIMESTAMP(3),
  "country" TEXT,
  "city" TEXT,
  "default_privacy" "UserDefaultPrivacy" NOT NULL DEFAULT 'private',
  "status" "UserStatus" NOT NULL DEFAULT 'active',
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE "places" (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "name" TEXT NOT NULL,
  "type" "PlaceType" NOT NULL,
  "country" TEXT,
  "province" TEXT,
  "city" TEXT,
  "district" TEXT,
  "address" TEXT,
  "latitude" DECIMAL(10,7) NOT NULL,
  "longitude" DECIMAL(10,7) NOT NULL,
  "geohash" TEXT NOT NULL,
  "boundary" geometry,
  "parent_place_id" UUID,
  "created_by_id" UUID,
  "is_sensitive" BOOLEAN NOT NULL DEFAULT false,
  "popularity_score" DOUBLE PRECISION NOT NULL DEFAULT 0,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE "posts" (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "user_id" UUID NOT NULL,
  "type" "PostType" NOT NULL,
  "title" TEXT,
  "description" TEXT,
  "visibility" "PostVisibility" NOT NULL,
  "place_id" UUID,
  "latitude" DECIMAL(10,7),
  "longitude" DECIMAL(10,7),
  "geohash" TEXT,
  "shot_at" TIMESTAMP(3),
  "published_at" TIMESTAMP(3),
  "status" "PostStatus" NOT NULL DEFAULT 'draft',
  "like_count" INTEGER NOT NULL DEFAULT 0,
  "comment_count" INTEGER NOT NULL DEFAULT 0,
  "share_count" INTEGER NOT NULL DEFAULT 0,
  "view_count" INTEGER NOT NULL DEFAULT 0,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "posts_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "posts_place_id_fkey" FOREIGN KEY ("place_id") REFERENCES "places"("id") ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE TABLE "media_assets" (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "post_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "media_type" "MediaType" NOT NULL,
  "original_url" TEXT,
  "thumbnail_url" TEXT,
  "preview_url" TEXT,
  "hls_url" TEXT,
  "width" INTEGER,
  "height" INTEGER,
  "duration" INTEGER,
  "size_bytes" BIGINT,
  "codec" TEXT,
  "file_hash" TEXT,
  "perceptual_hash" TEXT,
  "status" "MediaStatus" NOT NULL DEFAULT 'uploaded',
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "media_assets_post_id_fkey" FOREIGN KEY ("post_id") REFERENCES "posts"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "media_assets_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE "follows" (
  "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  "follower_id" UUID NOT NULL,
  "following_id" UUID NOT NULL,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "follows_follower_id_fkey" FOREIGN KEY ("follower_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "follows_following_id_fkey" FOREIGN KEY ("following_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

ALTER TABLE "places"
  ADD CONSTRAINT "places_parent_place_id_fkey"
  FOREIGN KEY ("parent_place_id") REFERENCES "places"("id") ON DELETE SET NULL ON UPDATE CASCADE;

ALTER TABLE "places"
  ADD CONSTRAINT "places_created_by_id_fkey"
  FOREIGN KEY ("created_by_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

CREATE UNIQUE INDEX "follows_follower_id_following_id_key" ON "follows"("follower_id", "following_id");
CREATE INDEX "posts_user_id_idx" ON "posts"("user_id");
CREATE INDEX "posts_place_id_idx" ON "posts"("place_id");
CREATE INDEX "posts_status_visibility_idx" ON "posts"("status", "visibility");
CREATE INDEX "media_assets_post_id_idx" ON "media_assets"("post_id");
CREATE INDEX "media_assets_user_id_idx" ON "media_assets"("user_id");
CREATE INDEX "places_name_idx" ON "places"("name");
CREATE INDEX "places_geohash_idx" ON "places"("geohash");
CREATE INDEX "places_parent_place_id_idx" ON "places"("parent_place_id");
CREATE INDEX "places_created_by_id_idx" ON "places"("created_by_id");
CREATE INDEX "places_location_idx" ON "places" USING GIST (
  ST_SetSRID(ST_MakePoint("longitude"::double precision, "latitude"::double precision), 4326)
);
CREATE INDEX "follows_follower_id_idx" ON "follows"("follower_id");
CREATE INDEX "follows_following_id_idx" ON "follows"("following_id");
