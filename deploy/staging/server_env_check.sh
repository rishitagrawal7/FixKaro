#!/usr/bin/env bash
# FixKaro: the server-env part of the release preflight, run ON THE SERVER so staging.env never leaves the box
# (DEPLOY_REVIEW_2 D-10, LAUNCH_AUTOMATION_REVIEW LA-14). Read-only. Prints PASS/FAIL per check, never a value.
#   bash ~/fixkaro/deploy/staging/server_env_check.sh            # exit 0 all pass, 1 something failed
# On the laptop, build_all.ps1 then needs no -ServerEnvFile (or only a redacted one with the 4 non-secret keys).
set -uo pipefail
set +x
cd "$(dirname "${BASH_SOURCE[0]}")"
[ -f staging.env ] || { echo "FAIL  staging.env missing in $(pwd)"; exit 1; }
FAILED=0
pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; FAILED=$((FAILED+1)); }
# The LAST copy of a key wins, as for compose; duplicates are a failure of their own (below)
get() { awk -v k="$1" 'index($0, k"=")==1 { v=substr($0, length(k)+2); gsub(/^["'"'"']|["'"'"']$/, "", v) } END { print v }' staging.env; }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

dups="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' staging.env | cut -d= -f1 | sort | uniq -d | wc -l)"
check "no key is set twice in staging.env (${dups} duplicated; names not shown)" '[ "${dups}" -eq 0 ]'
mode="$(stat -c %a staging.env)"
check "staging.env is readable by its owner only (mode ${mode})" '[ $(( 8#${mode} & 8#077 )) -eq 0 ]'
if [ -f backup.env ]; then bmode="$(stat -c %a backup.env)"; check "backup.env is readable by its owner only (mode ${bmode})" '[ $(( 8#${bmode} & 8#077 )) -eq 0 ]'; else fail "backup.env missing (off-box backups)"; fi
check "NODE_ENV is production (or unset: docker-compose.yml forces it)" '[ -z "$(get NODE_ENV)" ] || [ "$(get NODE_ENV)" = production ]'
check "TRUST_PROXY is a hop count, not true" '[ -z "$(get TRUST_PROXY)" ] || [[ "$(get TRUST_PROXY)" =~ ^[1-9]$ ]]'
check "DEV_SKIP_OTP is not true" '[ "$(get DEV_SKIP_OTP)" != true ]'
check "ADVANCED_MODULES is not true" '[ "$(get ADVANCED_MODULES)" != true ]'
check "AUTO_MIGRATE_ON_BOOT is not true" '[ "$(get AUTO_MIGRATE_ON_BOOT)" != true ]'
check "no YOUPI_* settings" '! grep -q "^YOUPI_" staging.env'
check "no live Razorpay key" '! grep -q "rzp_live_" staging.env'
# 32 bytes: 64 hex characters, or base64 / base64url of 32 bytes (same rule as the backend)
check "DATA_ENCRYPTION_KEY is 32 bytes" 'k="$(get DATA_ENCRYPTION_KEY)"; [[ "${k}" =~ ^[0-9a-fA-F]{64}$ ]] || [ "$(printf %s "${k}" | tr "_-" "/+" | base64 -d 2>/dev/null | wc -c)" -eq 32 ]'
check "JWT_SECRET is at least 32 characters" '[ "$(get JWT_SECRET | tr -d "\n" | wc -c)" -ge 32 ]'
check "POSTGRES_PASSWORD is hex (it sits in a URL)" '[[ "$(get POSTGRES_PASSWORD)" =~ ^[0-9a-f]{32,}$ ]]'
check "CORS_ORIGINS is set and has no wildcard" 'c="$(get CORS_ORIGINS)"; [ -n "${c}" ] && [[ "${c}" != *"*"* ]] && [[ "${c}" != *CHANGE_ME* ]]'
adapter="$(get SMS_ADAPTER)"; mode_file="${HOME}/.fixkaro-deploy/mode"
if [ "$(cat "${mode_file}" 2>/dev/null)" = pilot ]; then
  check "pilot: SMS_ADAPTER is msg91" '[ "${adapter}" = msg91 ]'
  for k in SMS_API_KEY SMS_TEMPLATE_ID SMS_SENDER_ID SMS_DLT_ENTITY_ID SMS_DLT_TEMPLATE_ID; do
    check "pilot: ${k} is set" '[ -n "$(get '"${k}"')" ] && [[ "$(get '"${k}"')" != *CHANGE_ME* ]]'
  done
else
  pass "staging mode: SMS_ADAPTER=${adapter:-gateway} (no real SMS; not for real users)"
fi
echo
if [ "${FAILED}" -gt 0 ]; then echo "SERVER ENV: ${FAILED} check(s) FAILED"; exit 1; fi
echo "SERVER ENV OK"
