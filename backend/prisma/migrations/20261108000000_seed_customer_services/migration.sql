-- 20261108000000_seed_customer_services
-- Idempotent seed for categories and customer-facing services (ASCII only)

-- Seed Categories
INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000001', 'Plumbing', 'plumbing', 'assets/categories/plumbing.jpg', 1, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000002', 'Electrical', 'electrical', 'assets/categories/electrical.jpg', 2, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000003', 'AC & Appliances', 'ac', 'assets/categories/ac.jpg', 3, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000004', 'Cleaning', 'cleaning', 'assets/categories/cleaning.jpg', 4, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000005', 'Carpentry', 'carpentry', 'assets/categories/carpentry.jpg', 5, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000006', 'Painting', 'painting', 'assets/categories/painting.jpg', 6, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000007', 'Pest Control', 'pest', 'assets/categories/pest.jpg', 7, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000008', 'Beauty at Home', 'beauty', 'assets/categories/beauty.jpg', 8, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000009', 'Appliance Repair', 'appliance', 'assets/categories/appliance.jpg', 9, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

INSERT INTO "service_categories" ("id", "name", "slug", "icon_url", "sort_order", "is_active", "created_at", "updated_at")
VALUES ('10000000-0000-0000-0000-000000000010', 'Home Tutor', 'tutor', 'assets/categories/tutor.jpg', 10, true, NOW(), NOW())
ON CONFLICT ("slug") DO NOTHING;

-- Seed Services
INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000001', id, 'Tap & Pipe Repair', 'Leak fixes, tap replacement, and pipe sealing', 29900, 45, 'Professional service by verified technician', true, 1, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'plumbing'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000002', id, 'Toilet & Sanitary Ware Fitting', 'Western toilet commode, flush cistern repair, washbasin install', 34900, 60, 'Professional service by verified technician', true, 2, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'plumbing'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000003', id, 'Overhead Water Tank Cleaning', 'Multi-stage antibacterial cleaning & sediment slurry removal', 79900, 90, 'Professional service by verified technician', true, 3, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'plumbing'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000004', id, 'RO Water Purifier Service & Filter', 'Filter membrane replacement, TDS check & complete sanitization', 39900, 45, 'Professional service by verified technician', true, 4, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'plumbing'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000005', id, 'Fan & Wiring Care', 'Ceiling fan mounting, switchboard check & wiring repairs', 34900, 30, 'Professional service by verified technician', true, 5, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'electrical'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000006', id, 'Switchboard & Socket Installation', 'Modular switch replacement, power socket installation for AC/Geyser', 19900, 30, 'Professional service by verified technician', true, 6, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'electrical'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000007', id, 'MCB & Distribution Board Repair', 'Main line tripping diagnostics, fuse replacement & MCB box fix', 44900, 45, 'Professional service by verified technician', true, 7, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'electrical'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000008', id, 'Inverter & Battery Wiring', 'Home inverter setup, battery acid water top-up, wiring sync', 49900, 60, 'Professional service by verified technician', true, 8, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'electrical'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000009', id, 'AC Service & Tune-up', 'High-pressure jet cleaning and performance optimization', 49900, 60, 'Professional service by verified technician', true, 9, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'ac'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000010', id, 'AC Gas Refill & Leak Fix', 'Fluorocarbon refrigerant gas top-up, pressure test & copper brazing', 149900, 60, 'Professional service by verified technician', true, 10, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'ac'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000011', id, 'AC Installation & Uninstallation', 'Mounting outdoor unit with heavy-duty brackets and piping', 79900, 90, 'Professional service by verified technician', true, 11, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'ac'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000012', id, 'Deep Home Cleaning', 'Full kitchen, bathroom, living area scrubbing & sanitization', 59900, 90, 'Professional service by verified technician', true, 12, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'cleaning'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000013', id, 'Intensive Bathroom Cleaning', 'Tile descaling, hard water stain removal & sanitary disinfection', 39900, 45, 'Professional service by verified technician', true, 13, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'cleaning'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000014', id, 'Kitchen & Chimney Degreasing', 'Heavy grease scrub, chimney baffle filter cleaning & countertop polish', 69900, 75, 'Professional service by verified technician', true, 14, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'cleaning'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000015', id, 'Sofa & Carpet Shampooing', 'Wet extraction vacuuming, fabric stain removal & deodorization', 49900, 60, 'Professional service by verified technician', true, 15, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'cleaning'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000016', id, 'Wooden Furniture Repair', 'Door alignment, lock fitting, drawer & hinge repairs', 39900, 45, 'Professional service by verified technician', true, 16, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'carpentry'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000017', id, 'Door Lock & Latch Fitting', 'Mortise lock installation, cylinder replacement & digital lock fitting', 29900, 30, 'Professional service by verified technician', true, 17, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'carpentry'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000018', id, 'Wall Shelf & Curtain Rod Mounting', 'Heavy-duty wall drilling, mirror hanging & TV unit assembly', 24900, 30, 'Professional service by verified technician', true, 18, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'carpentry'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000019', id, 'Wall Painting & Touch-up', 'Interior wall painting, patch repair & moisture waterproofing', 79900, 120, 'Professional service by verified technician', true, 19, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'painting'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000020', id, 'Waterproofing & Damp Cure', 'Chemical wall crack injection, dampness sealing & wall putty cure', 99900, 120, 'Professional service by verified technician', true, 20, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'painting'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000021', id, 'Exterior Weatherproof Painting', 'UV & fungal resistant outdoor exterior coating with primer base', 149900, 180, 'Professional service by verified technician', true, 21, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'painting'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000022', id, 'Full Home Pest Control', 'Odorless treatment for cockroaches, ants, termites & rodents', 69900, 60, 'Professional service by verified technician', true, 22, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'pest'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000023', id, 'Drill-and-Fill Termite Control', 'Subterranean termite chemical barrier injection along skirting walls', 129900, 90, 'Professional service by verified technician', true, 23, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'pest'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000024', id, 'Cockroach & Bed Bug Eradication', 'Herbal gel dotting inside kitchen cupboards & bed seam spraying', 49900, 45, 'Professional service by verified technician', true, 24, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'pest'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000025', id, 'Salon & Spa at Home', 'Facials, waxing, manicures & pedicures by trained beauticians', 49900, 60, 'Professional service by verified technician', true, 25, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'beauty'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000026', id, 'Bridal & Party Makeover', 'HD party makeup, saree draping & hairstyle styling by makeup artists', 199900, 120, 'Professional service by verified technician', true, 26, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'beauty'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000027', id, 'Hair Spa & Keratin Nourishment', 'Deep conditioning cream bath, steam treatment & hair strengthening', 79900, 60, 'Professional service by verified technician', true, 27, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'beauty'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000028', id, 'Appliance Diagnostics & Repair', 'Expert inspection for refrigerators, washing machines & ovens', 39900, 45, 'Professional service by verified technician', true, 28, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'appliance'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000029', id, 'Refrigerator Compressor & Cooling Fix', 'No-cooling diagnostics, thermostat replacement & gas top-up', 49900, 60, 'Professional service by verified technician', true, 29, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'appliance'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000030', id, 'Washing Machine Drum & Motor Repair', 'Drain pump, spin drum vibration fix, belt change for Front/Top load', 44900, 60, 'Professional service by verified technician', true, 30, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'appliance'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000031', id, 'Home Tutor (K-12 & Test Prep)', 'Verified 1-on-1 home tutors for Maths, Science, English & Exams', 49900, 60, 'Professional service by verified technician', true, 31, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'tutor'
ON CONFLICT ("id") DO NOTHING;

INSERT INTO "services" ("id", "category_id", "title", "description", "base_price_paise", "duration_minutes", "inclusions", "is_active", "sort_order", "created_at", "updated_at")
SELECT '20000000-0000-0000-0000-000000000032', id, 'Guitar & Keyboard Home Coaching', 'Personalized beginner-to-advanced lessons by certified musicians', 59900, 60, 'Professional service by verified technician', true, 32, NOW(), NOW()
FROM "service_categories" WHERE "slug" = 'tutor'
ON CONFLICT ("id") DO NOTHING;

