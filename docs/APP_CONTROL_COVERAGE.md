# FixKaro App Control Coverage Map (Phase 0)

Generated from scanning `lib/features/` and `backend/src/routes/`.

## Summary Counts (Baseline Scan)

| App | Dart Files | Hardcoded Business Items (Price / Phone / URL) | Backend-Driven | Admin-Controlled |
|---|---:|---:|---:|---:|
| `customer_app` (`customer`, `booking`, `cart`, `home`, `profile`) | 68 | 59 | 18 | 12 |
| `customer_web` (`customer_web`) | 34 | 49 | 10 | 8 |
| `worker_app` (`worker`) | 81 | 40 | 14 | 9 |

## Per-App, Per-Screen Coverage

### 1. Customer App (`customer_app`)
| Screen / File | Item | Kind | Status (Before -> Target) | Admin Module |
|---|---|---|---|---|
| `cart/presentation/checkout_screen.dart` | Fee labels, tip presets (₹50/₹150/₹500), COD limits, enabled payment methods | Price / Payment | HARDCODED -> ADMIN-CONTROLLED | Checkout & Payment Rules (Part A #1) |
| `booking/presentation/booking_summary_screen.dart` | Express fee, tip presets, minimum order, reschedule limits | Price / Limit | HARDCODED -> ADMIN-CONTROLLED | Booking Rules (Part A #2) |
| `booking/presentation/address_form_sheet.dart` | Sample phone `9876543210`, serviceability message | Phone / Text | HARDCODED -> ADMIN-CONTROLLED | Booking Rules / Localization (Part A #2, #4) |
| `booking/presentation/map_location_picker_screen.dart` | Nominatim reverse-geocode URL | URL | BACKEND -> BACKEND | Integrations Health (Part C #19) |
| `home/data/home_repository.dart` | Popular searches, synonyms, recommended/rebook rows, fallback ₹299 | List / Price | HARDCODED -> ADMIN-CONTROLLED | Discovery Control (Part A #5) |
| `core/services/app_config_service.dart` | Maintenance mode, force update, support phone/email, banners, FAQs | Config / Text | ADMIN-CONTROLLED -> ADMIN-CONTROLLED | App Control Plane / Versions (Part A #6, #7) |
| `core/services/feature_flag_service.dart` | Feature toggles, maintenance message | Flag | ADMIN-CONTROLLED -> ADMIN-CONTROLLED | Feature Flags & Rollouts (Part A #3) |
| `core/services/localization_service.dart` | Hindi/English UI strings | Text | BACKEND -> ADMIN-CONTROLLED | Localization Manager (Part A #4) |

### 2. Customer Web (`customer_web`)
| Screen / File | Item | Kind | Status (Before -> Target) | Admin Module |
|---|---|---|---|---|
| `customer_web/presentation/views/customer_web_home_view.dart` | Landing copy, testimonials, FAQs, city pages, fallback prices | Text / Price | HARDCODED -> ADMIN-CONTROLLED | Customer Web CMS & SEO (Part A #8) |
| `customer_web/presentation/views/customer_web_booking_view.dart` | Checkout payment methods, tip options, slot visibility, express fee | Price / Payment | HARDCODED -> ADMIN-CONTROLLED | Checkout & Booking Rules (Part A #1, #2) |
| `customer_web/presentation/views/customer_web_cart_modal.dart` | Cart min order & fee labels | Price / Text | HARDCODED -> ADMIN-CONTROLLED | Checkout & Payment Rules (Part A #1) |

### 3. Worker App (`worker_app`)
| Screen / File | Item | Kind | Status (Before -> Target) | Admin Module |
|---|---|---|---|---|
| `worker/data/worker_repository.dart` | Support phone `1800-419-7700`, Play Store URL, policy PDF URL, verification URL | Phone / URL | HARDCODED -> ADMIN-CONTROLLED | Worker Content & Versions (Part B #17, Part A #7) |
| `worker/data/worker_repository.dart` | Fallback earnings ranges (₹550–₹1,350), insurance limits | Price | HARDCODED -> ADMIN-CONTROLLED | Earnings & Withdrawals (Part B #14) |
| `worker/presentation/*` | Onboarding steps, KYC docs required, quiz pass mark | Rules | BACKEND -> ADMIN-CONTROLLED | Onboarding Config (Part B #11) |
| `worker/presentation/*` | Job offer expiry, max concurrent jobs, reject reasons | Rules | BACKEND -> ADMIN-CONTROLLED | Job Offer Engine (Part B #12) |
| `worker/presentation/*` | Geofence check-in radius, selfie check-in, SOS contact | Safety / Limit | BACKEND -> ADMIN-CONTROLLED | Worker Safety & Location (Part B #15) |
| `worker/presentation/*` | Single active device / rooted device gate | Security | BACKEND -> ADMIN-CONTROLLED | Device Integrity (Part B #16) |
