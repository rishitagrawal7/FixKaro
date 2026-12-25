#!/usr/bin/env bash
# Security checks of the built backend image and the running throwaway stack. Called by local_check.sh --image-checks
# (and so by .github/workflows/docker-smoke.yml). Read-only; prints PASS/FAIL lines; exit 1 on any FAIL.
#   bash image_checks.sh <image> <compose project>
set -uo pipefail
set +x
IMAGE="${1:?image}"; PROJECT="${2:?compose project}"
FAILED=0; SKIPPED=0
pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; FAILED=$((FAILED+1)); }
in_image() { docker run --rm --entrypoint sh "${IMAGE}" -c "$1"; }            # as the image's own user
in_image_root() { docker run --rm --user 0 --entrypoint sh "${IMAGE}" -c "$1"; }  # as root: scans see every folder

# 1. Non-root
cfg_user="$(docker image inspect -f '{{.Config.User}}' "${IMAGE}")"
uid="$(in_image 'id -u')" || uid=""
if [[ ! "${uid}" =~ ^[0-9]+$ ]]; then fail "could not run a container from ${IMAGE}: user id not read"
elif [ -n "${cfg_user}" ] && [ "${cfg_user}" != root ] && [ "${cfg_user}" != 0 ] && [ "${uid}" != 0 ]; then pass "image runs as non-root (${cfg_user}, uid ${uid})"
else fail "image runs as root (USER '${cfg_user}', uid ${uid})"; fi

# 2. Nothing secret or test-only inside the app folder (dependencies in node_modules are not ours: skipped)
leaks_rc=0; leaks_raw="$(in_image_root 'find / -xdev \( -path /proc -o -path /sys -o -path /app/node_modules -o -path /usr/local/lib/node_modules \) -prune -o \
  \( -name .env -o \( -name ".env.*" ! -name .env.example \) -o -name "*.jks" -o -name "*.keystore" -o -name "*.p12" -o -name "*.pem" \
     -o -name key.properties -o -name google-services.json -o -name .git -o -name "*.dump" \) -print 2>/dev/null')" || leaks_rc=$?
leaks="$(printf '%s' "${leaks_raw}" | grep -v '^/etc/ssl/' || true)"
if [ "${leaks_rc}" -ne 0 ]; then fail "secret-file scan did not run (docker exit ${leaks_rc})"
elif [ -z "${leaks}" ]; then pass "no .env, keystore, key, .git or dump file in the image"
else fail "found in the image: $(echo "${leaks}" | head -5 | paste -sd ' ' -)"; fi
tests_rc=0; tests="$(in_image_root 'find /app \( -path /app/node_modules \) -prune -o \( -type d \( -name tests -o -name __tests__ -o -name fixtures \) -o -name "*.test.ts" -o -name "*.test.js" -o -name "*.spec.ts" \) -print 2>/dev/null')" || tests_rc=$?
if [ "${tests_rc}" -ne 0 ]; then fail "test-file scan did not run (docker exit ${tests_rc})"
elif [ -z "${tests}" ]; then pass "no test folders, fixtures or *.test files in /app"
else fail "test files in the image: $(echo "${tests}" | head -5 | paste -sd ' ' -)"; fi

# 2b. Production dependencies only
dev_rc=0; dev="$(in_image 'for p in typescript vitest tsx puppeteer-core autocannon; do [ ! -e "/app/node_modules/$p" ] || echo "$p"; done')" || dev_rc=$?
if [ "${dev_rc}" -ne 0 ]; then fail "dev-dependency check did not run (docker exit ${dev_rc})"
elif [ -z "${dev}" ]; then pass "no dev dependencies in the image"
else fail "dev dependencies in the image: $(echo "${dev}" | paste -sd ' ' -)"; fi

# 3. Files the app needs are readable by the image user (LAUNCH_AUTOMATION_REVIEW LA-01)
# Note: CI checkouts are 0644, so this proves the image layout, not the server umask case (git_pub covers that)
un_rc=0; unreadable="$(in_image 'for f in $(find /app/dist /app/prisma /app/ops /app/package.json /app/entrypoint.sh -type f 2>/dev/null); do [ -r "$f" ] || echo "$f"; done; [ -r /app/prisma/schema.prisma ] || echo /app/prisma/schema.prisma; [ -x /app/entrypoint.sh ] || echo "/app/entrypoint.sh (not executable)"')" || un_rc=$?
if [ "${un_rc}" -ne 0 ]; then fail "readability check did not run (docker exit ${un_rc})"
elif [ -z "${unreadable}" ]; then pass "dist, prisma, ops, package.json and entrypoint are readable by the image user"
else fail "not readable by the image user: $(echo "${unreadable}" | head -5 | paste -sd ' ' -)"; fi
wr_rc=0; writable="$(in_image 'find /app -path /app/node_modules -prune -o -type f -perm -o+w -print 2>/dev/null')" || wr_rc=$?
writable="$(printf '%s' "${writable}" | head -5)"
if [ "${wr_rc}" -ne 0 ]; then fail "world-writable scan did not run (docker exit ${wr_rc})"
elif [ -z "${writable}" ]; then pass "no world-writable files in /app"; else fail "world-writable: $(echo "${writable}" | paste -sd ' ' -)"; fi

# 4. Postgres (and Redis) are not published to the host
pg="$(docker ps --filter "label=com.docker.compose.project=${PROJECT}" --filter "label=com.docker.compose.service=postgres" -q | head -1)"
if [ -z "${pg}" ]; then fail "postgres container of ${PROJECT} not found"
elif ! pg_ports="$(docker port "${pg}")"; then fail "postgres ports could not be read"
elif [ -n "${pg_ports}" ]; then fail "postgres publishes a port to the host: $(echo "${pg_ports}" | paste -sd ' ' -)"
else pass "postgres has no published port"; fi
rd="$(docker ps --filter "label=com.docker.compose.project=${PROJECT}" --filter "label=com.docker.compose.service=redis" -q | head -1)"
if [ -z "${rd}" ]; then fail "redis container of ${PROJECT} not found"
elif ! rd_ports="$(docker port "${rd}")"; then fail "redis ports could not be read"
elif [ -n "${rd_ports}" ]; then fail "redis publishes a port to the host"
else pass "redis has no published port"; fi
if ! command -v ss >/dev/null; then SKIPPED=1; printf 'SKIP  host port check: no ss on this system (run it on Linux)\n'
elif ! listening="$(ss -ltn 2>/dev/null)"; then fail "SKIPPED host port check: 'ss' failed"
elif echo "${listening}" | awk '{print $4}' | grep -qE '(^|:)(5432|6379)$'; then fail "something listens on 5432/6379 on the host"
else pass "nothing listens on 5432/6379 on the host"; fi

echo
[ "${FAILED}" -gt 0 ] && { echo "IMAGE CHECKS: ${FAILED} failed"; exit 1; }
[ "${SKIPPED}" -gt 0 ] && { echo "IMAGE CHECKS INCOMPLETE: nothing failed, the host port check was skipped"; exit 2; }
echo "IMAGE CHECKS OK"; exit 0
