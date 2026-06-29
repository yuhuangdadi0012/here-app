CREATE INDEX "posts_status_visibility_latitude_longitude_idx" ON "posts"("status", "visibility", "latitude", "longitude");
CREATE INDEX "places_latitude_longitude_idx" ON "places"("latitude", "longitude");
