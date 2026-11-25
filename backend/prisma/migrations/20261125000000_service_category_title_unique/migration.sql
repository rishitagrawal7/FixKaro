-- CreateIndex: Enforce unique (category_id, title) on services to prevent duplicate catalog entries
CREATE UNIQUE INDEX IF NOT EXISTS "services_category_id_title_key" ON "services"("category_id", "title");
