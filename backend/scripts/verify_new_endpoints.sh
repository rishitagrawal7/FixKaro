#!/usr/bin/env bash
BASE="http://127.0.0.1:3000"
: "${ADMIN_EMAIL:?Set ADMIN_EMAIL}" "${ADMIN_PASSWORD:?Set ADMIN_PASSWORD}"

# Login to get token
TOKEN=$(curl -s -X POST "$BASE/api/v1/auth/login" \
  -H "Content-Type: application/json" \
  -d "{\"email\":\"$ADMIN_EMAIL\",\"password\":\"$ADMIN_PASSWORD\"}" | \
  python3 -c "import sys,json; print(json.load(sys.stdin)['data']['accessToken'])" 2>/dev/null)

if [ -z "$TOKEN" ]; then
  echo "ERROR: Could not get auth token"
  exit 1
fi
echo "Token obtained"

AUTH="-H \"Authorization: Bearer $TOKEN\" -H \"Content-Type: application/json\""

check() {
  METHOD=$1; URL=$2; BODY=$3
  if [ -n "$BODY" ]; then
    CODE=$(curl -s -o /dev/null -w "%{http_code}" -X "$METHOD" "$BASE$URL" \
      -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "$BODY")
  else
    CODE=$(curl -s -o /dev/null -w "%{http_code}" -X "$METHOD" "$BASE$URL" \
      -H "Authorization: Bearer $TOKEN")
  fi
  if [ "$CODE" = "200" ] || [ "$CODE" = "201" ]; then
    echo "OK($CODE)  $METHOD $URL"
  else
    echo "FAIL($CODE)  $METHOD $URL"
  fi
}

check POST /api/v1/admin/ai-copilot/query '{"query":"What alerts need attention today?"}'
check GET  /api/v1/admin/ai-copilot/history
check GET  /api/v1/admin/bi/overview
check GET  /api/v1/admin/capacity/overview
check GET  /api/v1/admin/governance/overview
check GET  /api/v1/admin/sla/dashboard
check GET  /api/v1/admin/revenue-leakage/exceptions
check GET  /api/v1/admin/forecasting/overview
check POST /api/v1/admin/forecasting/simulate-scenario '{"scenarioType":"HIGH_DEMAND","demandGrowthPercent":20}'
check GET  /api/v1/admin/dr/dashboard
check GET  /api/v1/admin/dr/history
check GET  /api/v1/admin/import/jobs
check POST /api/v1/admin/import/preview '{"datasetType":"WORKERS","payloadRows":[{"phone":"9876543210","name":"Test"}]}'
check POST /api/v1/admin/import/execute '{"datasetType":"WORKERS","payloadRows":[{"phone":"9876543210","name":"Test"}]}'
