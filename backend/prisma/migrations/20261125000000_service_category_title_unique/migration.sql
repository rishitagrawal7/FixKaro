-- Merge/repoint any existing duplicate (category_id, title) services before creating the unique index
DO $$
DECLARE
  grp RECORD;
  keep_id UUID;
  drop_ids UUID[];
BEGIN
  FOR grp IN
    SELECT category_id, title,
           (ARRAY_AGG(id ORDER BY created_at ASC, id ASC))[1] AS canonical_id,
           (ARRAY_AGG(id ORDER BY created_at ASC, id ASC))[2:] AS duplicate_ids
    FROM services
    GROUP BY category_id, title
    HAVING COUNT(*) > 1
  LOOP
    keep_id := grp.canonical_id;
    drop_ids := grp.duplicate_ids;

    -- Re-point booking_items to canonical service
    UPDATE booking_items SET service_id = keep_id WHERE service_id = ANY(drop_ids);

    -- Re-point service_price_histories if table exists
    IF to_regclass('public.service_price_histories') IS NOT NULL THEN
      UPDATE service_price_histories SET service_id = keep_id WHERE service_id = ANY(drop_ids);
    END IF;

    -- Re-point or remove duplicate area_service_prices, service_addons, customer_favorites
    IF to_regclass('public.area_service_prices') IS NOT NULL THEN
      DELETE FROM area_service_prices WHERE service_id = ANY(drop_ids);
    END IF;
    IF to_regclass('public.service_addons') IS NOT NULL THEN
      DELETE FROM service_addons WHERE service_id = ANY(drop_ids);
    END IF;
    IF to_regclass('public.customer_favorites') IS NOT NULL THEN
      DELETE FROM customer_favorites WHERE service_id = ANY(drop_ids);
    END IF;

    -- Remove duplicate service rows
    DELETE FROM services WHERE id = ANY(drop_ids);
  END LOOP;
END $$;

-- CreateIndex: Enforce unique (category_id, title) on services to prevent duplicate catalog entries
CREATE UNIQUE INDEX IF NOT EXISTS "services_category_id_title_key" ON "services"("category_id", "title");
