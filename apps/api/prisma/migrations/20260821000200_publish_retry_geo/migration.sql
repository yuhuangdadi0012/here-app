ALTER TABLE "posts" ADD COLUMN "publish_request_id" UUID;
CREATE UNIQUE INDEX "posts_user_id_publish_request_id_key" ON "posts"("user_id", "publish_request_id");
CREATE INDEX "posts_public_location_idx" ON "posts" USING GIST (
  (ST_SetSRID(ST_MakePoint("longitude"::double precision, "latitude"::double precision), 4326)::geography)
) WHERE "status" = 'published' AND "visibility" = 'public'
  AND NOT "is_sensitive_location" AND "latitude" IS NOT NULL AND "longitude" IS NOT NULL;
