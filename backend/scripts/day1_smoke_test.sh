#!/usr/bin/env bash
# FixKaro Day-1 Staging Smoke-Test Script (curl-based)
# Usage: BASE_URL=https://staging-api.fixkaro.in TEST_PHONE=+919999999999 bash backend/scripts/day1_smoke_test.sh
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:3000}"
TEST_PHONE="${TEST_PHONE:-+919999999999}"
TEST_PINCODE="${TEST_PINCODE:-474001}"

echo "==> 1. Health check: ${BASE_URL}/health"
curl -fsS "${BASE_URL}/health" | grep -q '"ok"' && echo "OK: /health" || { echo "FAIL: /health"; exit 1; }

echo "==> 2. Readiness check: ${BASE_URL}/ready"
curl -fsS "${BASE_URL}/ready" && echo "OK: /ready"

echo "==> 3. Public services catalog"
curl -fsS "${BASE_URL}/api/v1/services" | grep -q '"success":true' && echo "OK: /api/v1/services"

echo "==> 4. Serviceability check for Gwalior pincode ${TEST_PINCODE}"
curl -fsS "${BASE_URL}/api/v1/service-areas/check?pincode=${TEST_PINCODE}" && echo ""

echo "==> 5. Request Customer OTP"
OTP_RESP=$(curl -fsS -X POST "${BASE_URL}/api/v1/auth/otp/request" \
  -H "Content-Type: application/json" \
  -d "{\"phone\":\"${TEST_PHONE}\",\"role\":\"CUSTOMER\"}")
echo "OTP request response: ${OTP_RESP}"

echo "==> 6. Verify Admin auth rejects unauthenticated access (expect 401)"
ADMIN_CODE=$(curl -s -o /dev/null -w "%{http_code}" "${BASE_URL}/api/v1/admin/dashboard")
if [ "$ADMIN_CODE" = "401" ]; then
  echo "OK: /api/v1/admin/dashboard returned 401 without token"
else
  echo "FAIL: expected 401, got ${ADMIN_CODE}"
  exit 1
fi

echo "==> 7. Verify Open-Redirect / CORS rejection for evil origin"
CORS_HEADER=$(curl -s -I -H "Origin: https://evil.example.com" "${BASE_URL}/health" | grep -i "access-control-allow-origin" || true)
if echo "$CORS_HEADER" | grep -qi "evil.example.com"; then
  echo "FAIL: CORS allowed evil.example.com"
  exit 1
else
  echo "OK: CORS rejected evil.example.com"
fi

echo "==> Day-1 Staging Smoke Test PASSED"
