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

    -- Re-point or remove duplicate area_service_prices, service_addons, customer_favorites without data loss
    IF to_regclass('public.area_service_prices') IS NOT NULL THEN
      UPDATE area_service_prices asp
      SET service_id = keep_id
      WHERE service_id = ANY(drop_ids)
        AND NOT EXISTS (
          SELECT 1 FROM area_service_prices existing
          WHERE existing.service_id = keep_id AND existing.pincode = asp.pincode
        );
      DELETE FROM area_service_prices WHERE service_id = ANY(drop_ids);
    END IF;
    IF to_regclass('public.service_addons') IS NOT NULL THEN
      UPDATE service_addons SET service_id = keep_id WHERE service_id = ANY(drop_ids);
    END IF;
    IF to_regclass('public.customer_favorites') IS NOT NULL THEN
      UPDATE customer_favorites cf
      SET service_id = keep_id
      WHERE service_id = ANY(drop_ids)
        AND NOT EXISTS (
          SELECT 1 FROM customer_favorites existing
          WHERE existing.customer_id = cf.customer_id AND existing.service_id = keep_id
        );
      DELETE FROM customer_favorites WHERE service_id = ANY(drop_ids);
    END IF;

    -- Columns that hold service ids without a foreign key: repoint them too, so nothing is left
    -- pointing at a deleted service (arrays keep each id once)
    IF to_regclass('public.commission_rules') IS NOT NULL THEN
      UPDATE commission_rules SET service_id = keep_id WHERE service_id = ANY(drop_ids);
    END IF;
    IF to_regclass('public.worker_certificates') IS NOT NULL THEN
      UPDATE worker_certificates SET service_id = keep_id::text WHERE service_id = ANY(drop_ids::text[]);
    END IF;
    IF to_regclass('public.coupons') IS NOT NULL THEN
      UPDATE coupons
      SET service_ids = ARRAY(
        SELECT DISTINCT CASE WHEN s = ANY(drop_ids::text[]) THEN keep_id::text ELSE s END FROM unnest(service_ids) s
      )
      WHERE service_ids && drop_ids::text[];
    END IF;
    IF to_regclass('public.worker_profiles') IS NOT NULL THEN
      UPDATE worker_profiles
      SET selected_services = ARRAY(
        SELECT DISTINCT CASE WHEN s = ANY(drop_ids::text[]) THEN keep_id::text ELSE s END FROM unnest(selected_services) s
      )
      WHERE selected_services && drop_ids::text[];
    END IF;
    IF to_regclass('public.amc_service_plans') IS NOT NULL THEN
      UPDATE amc_service_plans
      SET eligible_services = ARRAY(
        SELECT DISTINCT CASE WHEN s = ANY(drop_ids::text[]) THEN keep_id::text ELSE s END FROM unnest(eligible_services) s
      )
      WHERE eligible_services && drop_ids::text[];
    END IF;

    -- Remove duplicate service rows
    DELETE FROM services WHERE id = ANY(drop_ids);
  END LOOP;
END $$;

-- CreateIndex: Enforce unique (category_id, title) on services to prevent duplicate catalog entries
CREATE UNIQUE INDEX IF NOT EXISTS "services_category_id_title_key" ON "services"("category_id", "title");
