#!/usr/bin/env bash
# Fake-failure tests for the go/no-go, smoke, deploy, evidence and cloud scripts: each one breaks something and
# checks that the script does NOT report PASS / GO / OK. No real network, docker, aws or secrets (fakes on PATH,
# servers on 127.0.0.1 only). Windows (Git Bash) with node and Windows PowerShell:
#   bash scripts/tests/failclosed_tests.sh            # all
#   bash scripts/tests/failclosed_tests.sh smoke env  # only the named groups
set -uo pipefail
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
GROUPS_WANTED="${*:-smoke image local env deploy monitor bootstrap gonogo pilotrelease hardening build ops evidence workflow cloud}"

# ---------------------------------------------------------------------------------------------------------------
if want smoke; then
  P11=$(freeport); P12=$(freeport); P13=$(freeport); P14=$(freeport)
  run bash "${ROOT}/scripts/staging/smoke.sh" --api http://127.0.0.1:1 --web http://127.0.0.1:1 --skip-tls
  expect 'smoke.sh: unreachable server passes nothing about headers or CORS' 1 \
    --not 'PASS  API hides' --not 'PASS  CORS refuses' --not 'no outside script host'
  run ps "$(win "${ROOT}/scripts/staging/smoke.ps1")" -Api http://127.0.0.1:1 -Web http://127.0.0.1:1 -SkipTls
  expect 'smoke.ps1: unreachable server passes nothing about headers or CORS' 1 \
    --not 'PASS  API hides' --not 'PASS  CORS refuses' --not 'no outside script host'
  serve "${ROOT}/scripts/staging/selftest/fake_staging.mjs" --api-port ${P11} --web-port ${P12}
  run bash "${ROOT}/scripts/staging/smoke.sh" --api http://127.0.0.1:${P11} --web http://127.0.0.1:${P12} --skip-tls
  expect 'smoke.sh: healthy fake but TLS skipped is INCOMPLETE (2), never PASSED' 2 --has 'SMOKE INCOMPLETE' --not 'SMOKE PASSED'
  serve "${ROOT}/scripts/staging/selftest/fake_staging.mjs" --api-port ${P13} --web-port ${P14} --break cors
  run bash "${ROOT}/scripts/staging/smoke.sh" --api http://127.0.0.1:${P13} --web http://127.0.0.1:${P14} --skip-tls
  expect 'smoke.sh: each CORS failure has its own name' 1 --has 'FAIL  CORS wildcard' --not 'FAIL  CORS -'
  cors() {  # cors BREAK : fake API whose admin site is a second origin; sets API/WEB/ADM
    local a w d; a=$(freeport); w=$(freeport); d=$(freeport)
    serve "${ROOT}/scripts/staging/selftest/fake_staging.mjs" --api-port $a --web-port $w --admin-port $d --break "$1"
    API="http://127.0.0.1:$a"; WEB="http://127.0.0.1:$w"; ADM="http://127.0.0.1:$d"
  }
  sh_smoke() { run bash "${ROOT}/scripts/staging/smoke.sh" --api "${API}" --web "${WEB}" --admin "${ADM}/" --skip-tls; }
  ps_smoke() { run ps "$(win "${ROOT}/scripts/staging/smoke.ps1")" -Api "${API}" -Web "${WEB}" -Admin "${ADM}/" -SkipTls; }
  for tool in sh ps; do
    cors none; ${tool}_smoke
    expect "smoke.${tool}: admin origin and app headers allowed (control)" 2 --has "CORS allows the app headers from ${ADM}" --has "CORS allows the app headers from ${WEB}"
    cors admincors; ${tool}_smoke; expect "smoke.${tool}: blocked admin origin FAILS" 1 --has 'CORS admin origin'
    cors appheaders; ${tool}_smoke
    expect "smoke.${tool}: missing app headers FAIL for web and admin" 1 --has "CORS app headers from ${ADM}" --has "CORS app headers from ${WEB}" --has 'x-step-up-proof'
  done
fi

# ---------------------------------------------------------------------------------------------------------------
if want image; then
  B="${T}/img"
  shim "${B}/docker" 'case "$1" in image) echo fastify;; run) [ -n "${RUN_FAILS:-}" ] && exit 125; case "${@: -1}" in "id -u") echo 1001;; esac;; ps) [ -n "${NO_REDIS:-}" ] && case "$*" in *redis*) exit 0;; esac; echo cid;; port) :;; esac; exit 0'
  shim "${B}/ss" 'exit 0'
  run env PATH="${B}:${PATH}" RUN_FAILS=1 bash "${ROOT}/deploy/staging/image_checks.sh" img proj
  expect 'image_checks: every docker run failing is not OK' 1 --has 'did not run' --has 'user id not read' --not 'IMAGE CHECKS OK'
  run env PATH="${B}:${PATH}" NO_REDIS=1 bash "${ROOT}/deploy/staging/image_checks.sh" img proj
  expect 'image_checks: missing redis container is not OK' 1 --has 'redis container' --not 'IMAGE CHECKS OK'
  shim "${B}/ss" 'exit 1'
  run env PATH="${B}:${PATH}" bash "${ROOT}/deploy/staging/image_checks.sh" img proj
  expect 'image_checks: unusable ss is SKIPPED and not OK' 1 --has 'SKIPPED host port check' --not 'IMAGE CHECKS OK'
  rm -f "${B}/ss"
  if ! command -v ss >/dev/null; then
    run env PATH="${B}:${PATH}" bash "${ROOT}/deploy/staging/image_checks.sh" img proj
    expect 'image_checks: no ss on this PC is INCOMPLETE (2), not OK and not FAIL' 2 --has 'IMAGE CHECKS INCOMPLETE' --not 'IMAGE CHECKS OK'
  fi
  shim "${B}/ss" 'exit 0'
  run env PATH="${B}:${PATH}" bash "${ROOT}/deploy/staging/image_checks.sh" img proj
  expect 'image_checks: healthy fake is OK (control)' 0 --has 'IMAGE CHECKS OK'
fi

# ---------------------------------------------------------------------------------------------------------------
if want local; then
  B="${T}/lc/bin"; R="${T}/lc/repo"
  mkdir -p "${R}/deploy/staging" "${R}/scripts/staging"
  cp "${ROOT}"/deploy/staging/{local_check.sh,image_checks.sh,staging.env.example,docker-compose.yml} "${R}/deploy/staging/"
  shim "${B}/docker" 'case "$1" in inspect) echo healthy;; compose) case "$*" in *" ps -q"*) echo cid;; esac;; esac; exit 0'
  shim "${B}/curl" 'case "$*" in *ready*) echo "{\"database\":\"connected\"}";; *health*) echo "{\"status\":\"ok\"}";; esac'
  printf '#!/usr/bin/env bash\necho "PASS  /health"\nexit 1\n' > "${R}/scripts/staging/smoke.sh"
  run env PATH="${B}:${PATH}" bash "${R}/deploy/staging/local_check.sh"
  expect 'local_check: smoke that stops half-way is a failure' 1 --has 'did not finish' --not 'LOCAL CHECK DONE'
  printf '#!/usr/bin/env bash\necho "PASS  /health"\necho "Summary: 1 passed, 0 failed, 0 skipped"\n' > "${R}/scripts/staging/smoke.sh"
  run env PATH="${B}:${PATH}" bash "${R}/deploy/staging/local_check.sh"
  expect 'local_check: finished smoke passes (control)' 0 --has 'LOCAL CHECK DONE'
fi

# ---------------------------------------------------------------------------------------------------------------
if want pilotrelease; then
  R="${T}/pr"; SDK="${T}/prsdk/build-tools/35.0.0"; BIN="${T}/prbin"; APKS="${R}/build/app/outputs/flutter-apk"
  mkdir -p "${R}/scripts/release" "${R}/docs/pilot-ops" "${R}/lib/core/config" "${R}/android/app" "${SDK}" "${BIN}"
  cp "${ROOT}/scripts/release/make_pilot_release.ps1" "${R}/scripts/release/"
  cp "${ROOT}/docs/pilot-ops/RELEASES.md" "${R}/docs/pilot-ops/"
  # fake SDK: the "APK" file holds its own badging text, and <apk>.sig what apksigner would print
  printf '@type "%%~3"\r\n' > "${SDK}/aapt.bat"
  printf '@if not exist "%%~3.sig" exit /b 1\r\n@type "%%~3.sig"\r\n' > "${SDK}/apksigner.bat"
  printf '@echo package: name=%s versionCode=%s> build\\app\\outputs\\flutter-apk\\app-admin-release.apk\r\n@echo Signer #1 certificate SHA-1 digest: aad93e2dff83cdb5a43be9a4a8aa5563477811af> build\\app\\outputs\\flutter-apk\\app-admin-release.apk.sig\r\n' "'in.fixkaro.admin'" "'2'" > "${BIN}/flutter.bat"
  cat > "${R}/scripts/release/build_all.ps1" <<'EOF'
param([Parameter(ValueFromRemainingArguments=$true)]$rest)
$d = Join-Path $PSScriptRoot '..\..\build\app\outputs\flutter-apk'
New-Item -ItemType Directory -Force -Path $d | Out-Null
foreach ($a in 'customer', 'worker') {
  if ($env:FK_SKIP -eq $a) { continue }
  $pkg = "in.fixkaro.$a"; if ($env:FK_PKG) { $pkg = $env:FK_PKG }
  $code = '2'; if ($env:FK_CODE) { $code = $env:FK_CODE }
  $lines = @("package: name='$pkg' versionCode='$code' versionName='1.0.1'")
  if ($env:FK_DEBUG) { $lines += 'application-debuggable' }
  Set-Content -LiteralPath "$d\app-$a-release.apk" -Value $lines
  $sha = 'aad93e2dff83cdb5a43be9a4a8aa5563477811af'; if ($env:FK_SHA) { $sha = $env:FK_SHA }
  if (-not $env:FK_UNSIGNED) { Set-Content -LiteralPath "$d\app-$a-release.apk.sig" -Value "Signer #1 certificate SHA-1 digest: $sha" }
}
if ($env:FK_EDIT) { Add-Content -LiteralPath (Join-Path $PSScriptRoot "..\..\$env:FK_EDIT") -Value '// edited' }
Write-Host 'STUB BUILD RAN'
$rc = 0; if ($env:FK_RC) { $rc = [int]$env:FK_RC }
exit $rc
EOF
  printf 'name: fixkaro_app\nversion: 1.0.1+2\n' > "${R}/pubspec.yaml"
  echo "const String kAppVersion = '1.0.1';" > "${R}/lib/core/config/app_version.dart"
  printf 'build/\n**/google-services.json\n' > "${R}/.gitignore"
  echo '{}' > "${R}/android/app/google-services.json"
  rg() { git -C "${R}" -c user.email=t@example.invalid -c user.name=t -c core.autocrlf=false "$@"; }
  git init -q --bare "${T}/pr-origin.git"; git init -q "${R}"; rg config core.autocrlf false
  rg remote add origin "$(win "${T}/pr-origin.git")"; rg add -A; rg commit -qm base; BASE=$(rg rev-parse HEAD)
  rg push -q origin HEAD:refs/heads/main
  clean() { rg reset -q --hard "${BASE}"; rg clean -qfd; rm -rf "${R}/build"; rg push -qf origin "${BASE}:refs/heads/main"; mkdir -p "${R}/android/app"; echo '{}' > "${R}/android/app/google-services.json"; }
  onmain() { rg add -A; rg commit -qm change; rg push -q origin HEAD:refs/heads/main; }
  rel() {  # rel [VAR=x ...] [-- script args]
    local envs=(); while [ $# -gt 0 ] && [ "$1" != -- ]; do envs+=("$1"); shift; done; [ $# -gt 0 ] && shift
    run env ANDROID_HOME="$(win "${T}/prsdk")" PATH="${BIN}:${PATH}" "${envs[@]}" powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${R}/scripts/release/make_pilot_release.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -RazorpayKeyId rzp_test_fake123 "$@"
  }
  recorded() { grep -cE '^\| [0-9]{4}-' "${R}/docs/pilot-ops/RELEASES.md"; }
  refused() {  # refused NAME TEXT : exit 1, says why, records nothing
    expect "$1" 1 --has 'PILOT RELEASE REFUSED' --has "$2" --not ' OK: '
    check "$1 (nothing recorded)" '[ "$(recorded)" = 0 ]'
  }

  rel; expect 'pilot release: a clean main with good APKs passes (control)' 0 --has 'PILOT RELEASE 1.0.1+2 OK' --has 'STUB BUILD RAN'
  check 'pilot release: one line per app is recorded' '[ "$(recorded)" = 2 ] && grep -qF "| customer | 1.0.1 | 2 |" "${R}/docs/pilot-ops/RELEASES.md" && grep -qF "| worker | 1.0.1 | 2 |" "${R}/docs/pilot-ops/RELEASES.md"'
  check 'pilot release: the checksums match the copied APKs' '(cd "${R}/build/pilot-release/1.0.1+2" && sha256sum -c SHA256SUMS.txt >/dev/null 2>&1 && [ "$(wc -l < SHA256SUMS.txt)" -eq 2 ])'
  rel; expect 'pilot release: the uncommitted record makes the tree dirty' 1 --has 'not clean' --not 'STUB BUILD RAN'
  onmain; rel; expect 'pilot release: the same versionCode again is refused before building' 1 --has 'not higher than the last release 2' --not 'STUB BUILD RAN'

  clean; rel; rg checkout -q -- docs/pilot-ops/RELEASES.md; rel
  expect 'pilot release: dropping the record does not allow the same version twice' 1 --has 'already built on this PC' --not 'STUB BUILD RAN'
  clean; rel FK_EDIT=lib/core/config/app_version.dart; refused 'pilot release: a source file changed during the build is refused' 'source files changed during the build'
  clean; rel FK_EDIT=notes.txt; expect 'pilot release: another file the build rewrites is only listed' 0 --has 'WARN  rewritten by the build'
  clean; rel -- -ExpectMode staging; expect 'pilot release: staging without the server check is refused' 1 --has 'needs -ServerEnvChecked' --not 'STUB BUILD RAN'
  clean; touch "${R}/stray.txt"; rel; refused 'pilot release: an untracked file is refused' 'not clean'
  clean; rg commit -q --allow-empty -m local; rel; refused 'pilot release: a commit that is not on main is refused' 'is not origin/main'
  check 'pilot release: ...and nothing was built' '! grep -qF "STUB BUILD RAN" "${T}/out"'
  clean; rg remote set-url origin "$(win "${T}/pr-none.git")"
  run env ANDROID_HOME="$(win "${T}/prsdk")" powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${R}/scripts/release/make_pilot_release.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -RazorpayKeyId rzp_test_fake123
  refused 'pilot release: a failed fetch is refused' 'git fetch origin main failed'
  rg remote set-url origin "$(win "${T}/pr-origin.git")"
  clean; rm "${R}/android/app/google-services.json"; rel; refused 'pilot release: no google-services.json is refused' 'google-services.json is missing'
  clean; rg add -f android/app/google-services.json; rg commit -qm gs; rg push -q origin HEAD:refs/heads/main; rel
  refused 'pilot release: a committed google-services.json is refused' 'is committed'
  clean; echo "const String kAppVersion = '1.0.0';" > "${R}/lib/core/config/app_version.dart"; onmain; rel
  refused 'pilot release: kAppVersion behind pubspec is refused' "kAppVersion is '1.0.0'"
  clean; rg rm -q docs/pilot-ops/RELEASES.md; rg commit -qm norel; rg push -q origin HEAD:refs/heads/main; rel
  expect 'pilot release: a missing RELEASES.md is refused' 1 --has 'RELEASES.md is missing' --not 'STUB BUILD RAN'
  clean; echo '| 2026-01-01 | broken |' >> "${R}/docs/pilot-ops/RELEASES.md"; onmain; rel
  expect 'pilot release: an unreadable release line is refused' 1 --has 'unreadable release line' --not 'STUB BUILD RAN'

  clean; rel FK_PKG=com.example.fixkaro; refused 'pilot release: a com.example package is refused' 'has package com.example.fixkaro'
  clean; rel FK_SHA=1111111111111111111111111111111111111111; refused 'pilot release: another signing key is refused' 'not signed with the upload key'
  clean; rel FK_UNSIGNED=1; refused 'pilot release: an APK apksigner rejects is refused' 'apksigner verify failed'
  clean; rel FK_DEBUG=1; refused 'pilot release: a debuggable APK is refused' 'is debuggable'
  clean; rel FK_CODE=1; refused 'pilot release: an APK with another versionCode is refused' 'has versionCode 1'
  clean; mkdir -p "${APKS}"; echo "package: name='in.fixkaro.worker' versionCode='2'" > "${APKS}/app-worker-release.apk"
  echo 'Signer #1 certificate SHA-1 digest: aad93e2dff83cdb5a43be9a4a8aa5563477811af' > "${APKS}/app-worker-release.apk.sig"
  rel FK_SKIP=worker; refused 'pilot release: an APK left from an earlier build is not released' 'worker APK was not built'
  clean; rel FK_RC=1; refused 'pilot release: a failed build_all is refused' 'exit code 1'
  clean; rel FK_RC=2; refused 'pilot release: an incomplete build_all is refused for a pilot release' 'exit code 2'
  clean; rel FK_RC=2 -- -ExpectMode staging -ServerEnvChecked; expect 'pilot release: a staging build is accepted and labelled' 0 --has 'testers only'
  check 'pilot release: ...and recorded as staging' 'grep -qF "| staging |" "${R}/docs/pilot-ops/RELEASES.md"'
  clean; rel -- -IncludeAdmin; expect 'pilot release: admin only when asked' 0 --has 'PASS  admin'
  check 'pilot release: ...three lines with admin' '[ "$(recorded)" = 3 ]'
fi

# ---------------------------------------------------------------------------------------------------------------
if want hardening; then
  C="${ROOT}/deploy/staging/docker-compose.yml"
  holds() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
  svc() { awk -v s="  $1:" '{sub(/\r$/,"")} $0==s{f=1;next} f&&/^(  [a-z]|[a-z])/{exit} f' "${C}"; }
  holds 'hardening: every pulled image is pinned by digest' '! grep -E "^\s+image: " "${C}" | grep -v "fixkaro-backend:" | grep -qv "@sha256:[0-9a-f]\{64\}" && ! grep -h "amazon/aws-cli" "${ROOT}"/deploy/staging/{backup,restore-test}.sh | grep -qv "@sha256:[0-9a-f]\{64\}"'
  for s in pg-certs postgres redis sms-stub backend caddy; do
    holds "hardening: ${s} cannot gain privileges and has a memory limit" 'svc ${s} | grep -q "<<: \*hardening" && svc ${s} | grep -q "mem_limit:"'
  done
  holds 'hardening: the hardening block forbids new privileges' 'grep -q "security_opt: \[\"no-new-privileges:true\"\]" "${C}"'
  for s in sms-stub backend caddy; do holds "hardening: ${s} drops every capability" 'svc ${s} | grep -q "cap_drop: \[ALL\]"'; done
  holds 'hardening: the SMS stub is not root' 'svc sms-stub | grep -q "user: node"'
  holds 'hardening: Postgres, Redis and the backend publish no port' '[ -n "$(svc postgres)" ] && ! svc postgres | grep -q "ports:" && ! svc redis | grep -q "ports:" && ! svc backend | grep -q "ports:"'
  holds 'hardening: the SMS stub listens on this box only' 'svc sms-stub | grep -q "\"127.0.0.1:8025:8025\""'
  holds 'hardening: a restart needs no package download once the certificate exists' 'svc pg-certs | grep -B3 "apk add" | grep -q "if \[ ! -f /certs/server.key \]"'
  Y="${ROOT}/deploy/staging/Caddyfile"
  api() { sed -n '/^staging-api\./,$p' "${Y}"; }
  holds 'hardening: the API site has HSTS, CSP and frame headers' 'api | grep -q Strict-Transport-Security && api | grep -q "?Content-Security-Policy" && api | grep -q "X-Frame-Options \"DENY\""'
  holds 'hardening: the edge caps the request body' 'api | grep -q "max_size 6MB"'
  holds 'hardening: the edge times slow clients out' 'grep -q "read_header 10s" "${Y}" && grep -q "read_body 60s" "${Y}"'
  N="${ROOT}/backend/deployment/nginx.conf"
  holds 'hardening: the old stack logs no query string and sends HSTS' 'grep -q "\$request_method \$uri" "${N}" && ! grep -qF "\"\$request\"" "${N}" && ! grep -qF "http_referer\"" "${N}" && grep -q "add_header Strict-Transport-Security" "${N}"'
fi

# ---------------------------------------------------------------------------------------------------------------
if want env; then
  E="${T}/env"; mkdir -p "${E}/st" "${E}/home/.fixkaro-deploy"
  cp "${ROOT}/deploy/staging/server_env_check.sh" "${E}/st/"
  shim "${E}/bin/stat" 'case "$*" in *%a*) echo 600;; *) /usr/bin/stat "$@";; esac'
  {
    echo 'NODE_ENV=production'; echo 'TRUST_PROXY=1'
    echo "DATA_ENCRYPTION_KEY=$(printf 'a%.0s' $(seq 64))"
    echo "JWT_SECRET=$(printf 'j%.0s' $(seq 40))"
    echo "POSTGRES_PASSWORD=$(printf 'b%.0s' $(seq 40))"
    echo 'CORS_ORIGINS=https://staging.fake.in'
  } > "${E}/st/staging.env"; : > "${E}/st/backup.env"
  run env PATH="${E}/bin:${PATH}" HOME="${E}/home" bash "${E}/st/server_env_check.sh"
  expect 'server_env_check: no mode file is a failure, not "staging"' 1 --has 'deploy mode unknown' --not 'SERVER ENV OK'
  echo staging > "${E}/home/.fixkaro-deploy/mode"
  run env PATH="${E}/bin:${PATH}" HOME="${E}/home" bash "${E}/st/server_env_check.sh"
  expect 'server_env_check: good staging env passes (control)' 0 --has 'SERVER ENV OK'
  cp "${E}/st/staging.env" "${E}/good.env"
  for extra in 'AUTO_MIGRATE_ON_BOOT=true # temp' 'export AUTO_MIGRATE_ON_BOOT=true' ' YOUPI_X=1' 'DEV_SKIP_OTP=true' 'RAZORPAY_KEY_ID=rzp_live_abc' $'AUTO_MIGRATE_ON_BOOT=true\r'; do
    { cat "${E}/good.env"; printf '%s\n' "${extra}"; } > "${E}/st/staging.env"
    run env PATH="${E}/bin:${PATH}" HOME="${E}/home" bash "${E}/st/server_env_check.sh"
    expect "server_env_check: refuses '${extra//$'\r'/ (CRLF)}'" 1 --not 'SERVER ENV OK'
  done
  # ---- pilot: the bucket copy must be encrypted and the SMS stub must not hold the MSG91 key
  echo pilot > "${E}/home/.fixkaro-deploy/mode"
  pilotenv() { { cat "${E}/good.env"; echo 'SMS_ADAPTER=msg91'; for k in SMS_TEMPLATE_ID SMS_SENDER_ID SMS_DLT_ENTITY_ID SMS_DLT_TEMPLATE_ID; do echo "${k}=fake"; done; echo 'SMS_API_KEY=fake'; echo "SMS_STUB_API_KEY=$1"; } > "${E}/st/staging.env"; }
  envcheck() { run env PATH="${E}/bin:${PATH}" HOME="${E}/home" bash "${E}/st/server_env_check.sh"; }
  echo "BACKUP_AGE_RECIPIENT=age1$(printf '%058d' 0)" > "${E}/st/backup.env"
  pilotenv other-fake; envcheck; expect 'server_env_check: complete pilot env passes (control)' 0 --has 'SERVER ENV OK'
  pilotenv fake; envcheck; expect 'server_env_check: pilot with the MSG91 key in the stub is refused' 1 --has 'FAIL  pilot: the SMS stub'
  pilotenv other-fake; : > "${E}/st/backup.env"; envcheck
  expect 'server_env_check: pilot without backup encryption is refused' 1 --has 'FAIL  pilot: bucket backups are encrypted'
  echo staging > "${E}/home/.fixkaro-deploy/mode"
  cp "${E}/good.env" "${E}/st/staging.env"; echo 'STAGING_DOMAIN=fixkaro-sim.in' >> "${E}/st/staging.env"
  nonce="$(printf 'a%.0s' $(seq 32))"
  shim "${E}/bin/docker" 'case "$*" in compose*) echo cid;; *Created*) echo "${CREATED}";; *Running*) echo "${RUNNING:-true}";; *.Image*) echo "${IMG:-sha256:run}";; *StartedAt*) echo 2099-01-01T00:00:00Z;; esac'
  head1=1111111111111111111111111111111111111111
  shim "${E}/bin/git" 'case "$*" in *--short*) echo 1111111;; *) echo 1111111111111111111111111111111111111111;; esac'
  proofrun() { run env PATH="${E}/bin:${PATH}" HOME="${E}/home" "$@" bash "${E}/st/server_env_check.sh" --proof "${nonce}"; }
  proofrun CREATED=2099-01-01T00:00:00Z; expect 'server_env_check: no record of the running image gives no proof' 1 --has 'commit not proven' --not 'SERVER-ENV-PROOF'
  printf 'COMMIT=%s\nIMAGE=sha256:run\n' "${head1}" > "${E}/home/.fixkaro-deploy/running.env"
  proofrun CREATED=2099-01-01T00:00:00Z IMG=sha256:other; expect 'server_env_check: an image not recorded for this commit gives no proof' 1 --not 'SERVER-ENV-PROOF'
  printf 'COMMIT=%s\nIMAGE=sha256:run\n' 2222222222222222222222222222222222222222 > "${E}/home/.fixkaro-deploy/running.env"
  proofrun CREATED=2099-01-01T00:00:00Z; expect 'server_env_check: a record for another checkout gives no proof' 1 --not 'SERVER-ENV-PROOF'
  printf 'COMMIT=%s\nIMAGE=sha256:run\n' "${head1}" > "${E}/home/.fixkaro-deploy/running.env"
  touch -d 2001-01-01 "${E}/st/staging.env"   # an older saved copy moved into place: old mtime, new ctime
  proofrun CREATED=2010-01-01T00:00:00Z; expect 'server_env_check: an older copy put back over staging.env gives no proof' 1 --not 'SERVER-ENV-PROOF'
  run env PATH="${E}/bin:${PATH}" HOME="${E}/home" CREATED=2001-01-01T00:00:00Z bash "${E}/st/server_env_check.sh" --proof "${nonce}"
  expect 'server_env_check: a restarted container created before the edit gives no proof' 1 --not 'SERVER-ENV-PROOF'
  run env PATH="${E}/bin:${PATH}" HOME="${E}/home" CREATED=2099-01-01T00:00:00Z bash "${E}/st/server_env_check.sh" --proof "${nonce}"
  expect 'server_env_check: proof line carries the code, host and mode (control)' 0 --has "SERVER-ENV-PROOF v1 nonce=${nonce} api=staging-api.fixkaro-sim.in mode=staging"
  run env PATH="${E}/bin:${PATH}" HOME="${E}/home" CREATED=2099-01-01T00:00:00Z RUNNING=false bash "${E}/st/server_env_check.sh" --proof "${nonce}"
  expect 'server_env_check: a stopped container gives no proof' 1 --not 'SERVER-ENV-PROOF'
  shim "${E}/bin/head" 'exit 1'
  run env PATH="${E}/bin:${PATH}" HOME="${E}/home" bash "${E}/st/server_env_check.sh"
  expect 'server_env_check: unreadable staging.env fails' 1 --has 'cannot be read' --not 'SERVER ENV OK'
fi

# ---------------------------------------------------------------------------------------------------------------
if want deploy; then
  D="${T}/dp"; mkdir -p "${D}/bin" "${D}/fake"
  shim "${D}/bin/flock" 'exit 0'
  fake_clock "${D}/bin"
  shim "${D}/bin/docker" 'F="${FAKE}"; tag() { echo "$F/tag_$(echo "$1" | tr ":/" "__")"; }
case "$1" in info) exit 0;; image) [ "$2" = inspect ] && case "${@: -1}" in sha256:*) echo "${@: -1}";; *) cat "$(tag "${@: -1}")" 2>/dev/null || exit 1;; esac;;
 tag) v="$(cat "$(tag "$2")" 2>/dev/null || echo "$2")"; echo "$v" > "$(tag "$3")";;
 inspect) case "$*" in *.Image*) if [ -f "$F/stuck" ] && [ -f "$F/built" ]; then echo sha256:new; else cat "$(tag fixkaro-backend:staging)"; fi;; *) if [ -f "$F/unhealthy" ] && [ -f "$F/built" ] && grep -q sha256:old "$(tag fixkaro-backend:staging)"; then echo unhealthy; else echo healthy; fi;; esac;;
 compose) shift; while [ "$1" = --env-file ]; do shift 2; done
   case "$1" in ps) echo cid;; build) : > "$F/built"; echo sha256:new > "$(tag fixkaro-backend:staging)";;
   exec) shift; [ "$1" = -T ] && shift; svc="$1"; shift
     if [ "$svc" = backend ]; then echo "{\"database\":\"connected\"}"
     elif [[ "$*" == pg_dump* ]]; then echo PGDMP; elif [[ "$*" == pg_restore* ]]; then cat >/dev/null
     elif [[ "$*" == *psql* ]]; then case "${@: -1}" in *to_regclass*) echo t;; *migration_name*) echo 0001_init;; *count*) echo 0;; esac; fi;;
   esac;; esac; exit 0'
  git init -q --bare "${D}/origin.git"
  git -c core.autocrlf=false clone -q "${D}/origin.git" "${D}/app" 2>/dev/null
  A="${D}/app"; git -C "${A}" config core.autocrlf false; git -C "${A}" config user.email t@t; git -C "${A}" config user.name t
  mkdir -p "${A}/deploy/staging" "${A}/scripts/staging" "${A}/backend/prisma/migrations/0001_init"
  cp "${ROOT}"/deploy/staging/{deploy_update.sh,rollback.sh,ops_lib.sh,Caddyfile} "${A}/deploy/staging/"
  printf '#!/usr/bin/env bash\nexit 0\n' > "${A}/deploy/staging/migrate.sh"
  echo 'CREATE TABLE a(id int);' > "${A}/backend/prisma/migrations/0001_init/migration.sql"
  cat > "${A}/scripts/staging/smoke.sh" <<'EOF'
#!/usr/bin/env bash
new=false; grep -q sha256:new "$FAKE/tag_fixkaro-backend_staging" && new=true
[ -f "$FAKE/dies_before" ] && { echo "PASS  /health"; exit 1; }
[ -f "$FAKE/dies_after" ] && $new && { echo "PASS  /health"; exit 1; }
skipped=0; [ -f "$FAKE/skips_after" ] && $new && skipped=3
echo "PASS  /health"
[ -f "$FAKE/always_fails" ] && { echo "FAIL  pincode 474001 - not served"; echo "Summary: 1 passed, 1 failed, 0 skipped"; exit 1; }
[ -f "$FAKE/breaks_built" ] && [ -f "$FAKE/built" ] && { echo "FAIL  /ready - status 503"; echo "Summary: 0 passed, 1 failed, 0 skipped"; exit 1; }
[ -f "$FAKE/breaks_after" ] && $new && { echo "FAIL  /ready - status 503"; echo "Summary: 0 passed, 1 failed, 0 skipped"; exit 1; }
echo "Summary: 1 passed, 0 failed, ${skipped} skipped"
EOF
  printf 'deploy/staging/staging.env\ndeploy/staging/backups/\n' > "${A}/.gitignore"
  git -C "${A}" add -A; git -C "${A}" commit -qm v1; git -C "${A}" branch -M main; git -C "${A}" push -q origin main 2>/dev/null
  V1="$(git -C "${A}" rev-parse HEAD)"; echo x > "${A}/v2"; git -C "${A}" add -A; git -C "${A}" commit -qm v2; git -C "${A}" push -q origin main 2>/dev/null
  printf 'STAGING_DOMAIN=fixkaro-sim.in\n' > "${A}/deploy/staging/staging.env"
  dp() {  # dp FLAGFILE
    rm -rf "${D}/fake" "${D}/state"; mkdir -p "${D}/fake"; echo sha256:old > "${D}/fake/tag_fixkaro-backend_staging"; [ -n "$1" ] && : > "${D}/fake/$1"
    git -C "${A}" checkout -q --detach "${V1}"
    run env FAKE="${D}/fake" PATH="${D}/bin:${PATH}" FIXKARO_STATE_DIR="${D}/state" bash "${A}/deploy/staging/deploy_update.sh" --local-backup-only --watch-minutes 1 --yes
  }
  rolled_back() { check "$1: the old commit and image are really back" '[ "$(git -C "${A}" rev-parse HEAD)" = "${V1}" ] && [ "$(cat "${D}/fake/tag_fixkaro-backend_staging")" = sha256:old ]'; }
  dp dies_before; expect 'deploy_update: smoke that dies before the update changes nothing' 1 --has 'Nothing changed' --not 'DEPLOYED'
  dp dies_after;  expect 'deploy_update: smoke that dies after the update rolls back' 1 --has 'did not finish after the update' --has 'ROLLED BACK' --not 'DEPLOYED '
  rolled_back 'deploy_update: smoke that dies after the update'
  recorded() { grep -qxF "COMMIT=$1" "${D}/state/running.env" 2>/dev/null && grep -qxF "IMAGE=$2" "${D}/state/running.env"; }
  check 'deploy_update: an automatic rollback records what runs again' 'recorded "${V1}" sha256:old'
  dp skips_after; expect 'deploy_update: more SKIPPED checks after the update rolls back' 1 --has 'skipped more checks' --has 'ROLLED BACK' --not 'DEPLOYED '
  rolled_back 'deploy_update: more SKIPPED checks'
  dp breaks_after; expect 'deploy_update: a check that newly fails after the update rolls back' 1 --has 'passed before now fail' --has 'ROLLED BACK' --not 'DEPLOYED '
  rolled_back 'deploy_update: a newly failing check'
  rm -rf "${D}/fake" "${D}/state"; mkdir -p "${D}/fake"; echo sha256:old > "${D}/fake/tag_fixkaro-backend_staging"; : > "${D}/fake/dies_after"; : > "${D}/fake/unhealthy"
  git -C "${A}" checkout -q --detach "${V1}"
  run env FAKE="${D}/fake" PATH="${D}/bin:${PATH}" FIXKARO_STATE_DIR="${D}/state" bash "${A}/deploy/staging/deploy_update.sh" --local-backup-only --watch-minutes 1 --yes
  expect 'deploy_update: a rollback that never gets healthy says so and exits 2' 2 --not 'ROLLED BACK to'
  V2="$(git -C "${A}" rev-parse origin/main)"
  dp ''; expect 'deploy_update: a good update is deployed (control)' 0 --has 'DEPLOYED '
  check 'deploy_update: a deploy records the running commit and image' 'recorded "${V2}" sha256:new'
  sed -i '/^DEPLOYED_IMAGE=/d' "${D}/state/last_deploy.env"
  run env FAKE="${D}/fake" PATH="${D}/bin:${PATH}" FIXKARO_STATE_DIR="${D}/state" bash "${A}/deploy/staging/deploy_update.sh" --local-backup-only --watch-minutes 1 --yes
  check 'deploy_update: redeploying the same commit keeps the way back' '[ "${RC}" = 0 ] && grep -qxF "PREV_COMMIT=${V1}" "${D}/state/last_deploy.env"'
  run env FAKE="${D}/fake" PATH="${D}/bin:${PATH}" FIXKARO_STATE_DIR="${D}/state" bash "${A}/deploy/staging/rollback.sh" --yes
  check 'deploy_update: ... and a bare rollback.sh then really goes back' '[ "${RC}" = 0 ] && [ "$(git -C "${A}" rev-parse HEAD)" = "${V1}" ] && [ "$(cat "${D}/fake/tag_fixkaro-backend_staging")" = sha256:old ]'
  redo() { run env FAKE="${D}/fake" PATH="${D}/bin:${PATH}" FIXKARO_STATE_DIR="${D}/state" bash "${A}/deploy/staging/deploy_update.sh" --local-backup-only --watch-minutes 1 --yes; }
  dp ''; sed -i '/^DEPLOYED_IMAGE=/d' "${D}/state/last_deploy.env"; : > "${D}/fake/dies_before"; redo; rm -f "${D}/fake/dies_before" "${D}/fake/built"
  : > "${D}/fake/breaks_built"; redo
  check 'deploy_update: after a redeploy that stopped early, a rollback returns to what ran, not further back' '[ "${RC}" = 1 ] && [ "$(git -C "${A}" rev-parse HEAD)" = "${V2}" ] && grep -qxF "PREV_COMMIT=${V1}" "${D}/state/last_deploy.env"'
  rm -rf "${D}/fake" "${D}/state"; mkdir -p "${D}/fake"; echo sha256:old > "${D}/fake/tag_fixkaro-backend_staging"; : > "${D}/fake/dies_after"; : > "${D}/fake/stuck"
  git -C "${A}" checkout -q --detach "${V1}"; redo
  expect 'deploy_update: a rollback that leaves the new image running is not ROLLED BACK' 2 --not 'ROLLED BACK to'
  check 'deploy_update: ... and nothing is recorded as running' '[ ! -e "${D}/state/running.env" ]'
  dp always_fails; expect 'deploy_update: smoke failing before and after is not a success' 3 --has 'DEPLOYED, BUT SMOKE IS NOT PASSING' --not 'DEPLOYED '"$(git -C "${A}" rev-parse --short=12 origin/main)"
  again() { run env FAKE="${D}/fake" PATH="${D}/bin:${PATH}" FIXKARO_STATE_DIR="${D}/state" bash "${A}/deploy/staging/deploy_update.sh" --local-backup-only --watch-minutes 1 --yes; }
  # HEAD on the new commit, container still the old one (a killed run): must not say "already running"
  rm -rf "${D}/fake" "${D}/state"; mkdir -p "${D}/fake"; echo sha256:old > "${D}/fake/tag_fixkaro-backend_staging"
  git -C "${A}" checkout -q --detach origin/main; again
  expect 'deploy_update: HEAD on the target without proof is redeployed, not "already running"' 0 --has 'not proven' --not 'nothing to deploy'
  again; expect 'deploy_update: a recorded, running, healthy deploy is a no-op (control)' 0 --has 'nothing to deploy'
  rm -f "${D}/state/running.env"; : > "${D}/fake/always_fails"; again; rm -f "${D}/fake/always_fails"
  check 'deploy_update: a proven deploy gets its running record even while smoke fails' '[ "${RC}" = 3 ] && grep -qxF IMAGE=sha256:new "${D}/state/running.env"'
  sed -i 's/^NEW_COMMIT=.*/NEW_COMMIT=0000000000000000000000000000000000000000/' "${D}/state/last_deploy.env"; again
  expect 'deploy_update: a record for another commit is no proof, even with a healthy container' 0 --has 'not proven' --not 'nothing to deploy'
  : > "${D}/fake/always_fails"; again
  expect 'deploy_update: re-run with smoke failing stays 3, never "nothing to deploy"' 3 --has 'SMOKE IS NOT PASSING' --not 'nothing to deploy'
  rm -f "${D}/fake/always_fails"
fi

# ---------------------------------------------------------------------------------------------------------------
if want monitor; then
  M="${T}/mon"; mkdir -p "${M}/st/backups" "${M}/bin"
  printf 'STAGING_DOMAIN=fixkaro-sim.in\n' > "${M}/st/staging.env"; : > "${M}/st/backup.env"; : > "${M}/st/backups/fixkaro-staging-1.dump.uploaded"
  shim "${M}/bin/docker" '[ -n "${DOCKER_DOWN:-}" ] && exit 1; case "$*" in "ps -a"*--format*) echo "fixkaro-staging-backend-1 running Up";; "ps -aq"*) echo c1;; inspect*) echo 0;; "ps -q"*) echo x;; logs*) :;; exec*"count(*), coalesce"*) echo "0 0";; exec*) echo 0;; esac'
  shim "${M}/bin/curl" 'case "$*" in *health*) echo "{\"status\":\"ok\"}";; *ready*) echo "{\"database\":\"connected\"}";; esac'
  shim "${M}/bin/openssl" 'case "$*" in *x509*) echo "notAfter=Mar 20 00:00:00 2099 GMT";; *) cat >/dev/null;; esac'
  shim "${M}/bin/df" 'echo "h"; echo "/dev/root 100 10 90 10% /"'
  shim "${M}/bin/timeout" 'shift; "$@"'
  shim "${M}/bin/hostname" 'echo box'
  printf 'MemTotal: 1000 kB\nMemAvailable: 500 kB\n' > "${M}/meminfo"; export FIXKARO_MEMINFO="${M}/meminfo"   # Windows has no MemAvailable
  mon() { run env PATH="${M}/bin:${PATH}" FIXKARO_STAGING="${M}/st" FIXKARO_ALERT_ENV="${M}/none" FIXKARO_MONITOR_STATE="${M}/state" FIXKARO_MONITOR_LOG="${M}/log" "$@" bash "${ROOT}/deploy/staging/monitoring/monitor.sh" --status; }
  mon DOCKER_DOWN=1; expect 'monitor: docker not answering is a failure, exit 1' 1 --has 'docker did not answer' --not 'ok containers'
  mon DOCKER_DOWN=;  expect 'monitor: healthy fake exits 0 (control)' 0 --has 'ok containers'
  : > "${M}/reboot"; mon REBOOT_FILE="${M}/reboot"; expect 'monitor: a pending reboot is reported' 1 --has 'needs a reboot'
  printf 'TELEGRAM_BOT_TOKEN=1:fake\nTELEGRAM_CHAT_ID=1\nFAIL_AFTER=1\n' > "${M}/alert.env"
  shim "${M}/bin/stat" 'case "$*" in *%a*) echo 600;; *%u*) echo 0;; *) date +%s;; esac'
  shim "${M}/bin/flock" 'exit 0'
  shim "${M}/bin/curl" 'for a in "$@"; do [ "$a" = -K ] && { cat >/dev/null; echo sent >> "'"${M}"'/tries"; echo 500; exit 0; }; done; exit 22'
  monrun() { env PATH="${M}/bin:${PATH}" FIXKARO_STAGING="${M}/st" FIXKARO_ALERT_ENV="${M}/alert.env" FIXKARO_MONITOR_STATE="${M}/st2" FIXKARO_MONITOR_LOG="${M}/log2" FIXKARO_MONITOR_TEST=1 bash "${ROOT}/deploy/staging/monitoring/monitor.sh"; }
  : > "${M}/tries"; monrun; first="$(wc -l < "${M}/tries")"; monrun; second="$(wc -l < "${M}/tries")"
  { echo "first=${first} second=${second}"; cat "${M}/st2/check_health"; } > "${T}/out" 2>&1
  if [ "${first}" -gt 0 ] && [ "${second}" -gt "${first}" ] && grep -qE '^[0-9]+ 0 ' "${M}/st2/check_health"; then ok 'monitor: an alert that was not delivered is retried, not marked sent'; else bad 'monitor: undelivered alert marked as sent'; fi
  shim "${M}/bin/curl" 'for a in "$@"; do [ "$a" = -K ] && { cat >/dev/null; printf "%s\n" "$*" >> "'"${M}"'/msgs"; cat "'"${M}"'/code"; exit 0; }; done; case "$*" in *health*) echo "{\"status\":\"ok\"}";; *ready*) echo "{\"database\":\"connected\"}";; esac'
  shim "${M}/bin/docker" '[ -n "${DOCKER_DOWN:-}" ] && exit 1; case "$*" in "ps -a"*--format*) echo "fixkaro-staging-backend-1 running Up";; "ps -aq"*) echo c1;; inspect*) cat "'"${M}"'/restartcount";; esac'
  rm -rf "${M}/st2" "${M}/msgs"; echo 200 > "${M}/code"; echo 0 > "${M}/restartcount"
  for i in 1 2 3 4 5 6; do DOCKER_DOWN=1 monrun; done
  grep -c 'docker did not answer' "${M}/msgs" > "${T}/out" 2>&1
  if [ "$(grep -c 'FAILING restarts' "${M}/msgs")" -le 1 ]; then ok 'monitor: a docker outage alerts once, not every minute'; else bad 'monitor: docker outage floods alerts'; fi
  rm -rf "${M}/st2" "${M}/msgs"; monrun; echo 2 > "${M}/restartcount"; echo 500 > "${M}/code"; monrun; echo 200 > "${M}/code"; : > "${M}/msgs"; monrun
  cp "${M}/msgs" "${T}/out"
  if grep -q 'restarted 2 time' "${M}/msgs"; then ok 'monitor: a restart seen while alerts could not be sent is reported later'; else bad 'monitor: restart alert lost'; fi
  # ---- observability: fake backend log, database, memory; the log holds a phone number that must never leave it
  O="${M}/obs"; mkdir -p "${O}/bin"; cp "${M}"/bin/{openssl,df,timeout,flock,hostname} "${O}/bin/"
  shim "${O}/bin/stat" 'case "$*" in *%a*) echo 600;; *%u*) echo 0;; *) date +%s;; esac'
  shim "${O}/bin/docker" 'F="'"${O}"'"; case "$*" in
  "ps -a"*--format*) echo "fixkaro-staging-backend-1 running Up";; "ps -aq"*) echo c1;; inspect*) echo 0;;
  "ps -q"*service=backend*) echo be;; "ps -q"*service=postgres*) echo pg;;
  logs*) [ -f "$F/nologs" ] && exit 1; cat "$F/applog";;
  exec*default_transaction_read_only=on*) [ -f "$F/pgdown" ] && exit 2
    case "$*" in *"count(*), coalesce"*) cat "$F/sos";; *"SELECT (SELECT"*) echo "$*" > "$F/q.digest"; echo "12 9 1 0 1 2";; *) echo "$*" > "$F/q.waiting"; cat "$F/waiting";; esac;;
  exec*) exit 9;; esac'
  shim "${O}/bin/curl" 'F="'"${O}"'"; for a in "$@"; do [ "$a" = -K ] && { cfg="$(cat)"; case "$cfg" in
    *api.telegram.org*) printf "%s\n" "$*" >> "$F/msgs"; cat "$F/code";; *smtp*) cp "$F/state/mail.txt" "$F/mail";; *) echo "$cfg" >> "$F/beats";; esac; exit 0; }; done
  case "$*" in *health*) echo "{\"status\":\"ok\"}";; *ready*) echo "{\"database\":\"connected\"}";; esac'
  req() {  # req N URL STATUS : N requests the way pino writes them
    local i; for i in $(seq "$1"); do R=$((R+1))
      printf '{"level":30,"reqId":"r%s","req":{"method":"POST","url":"%s"},"msg":"incoming request"}\n{"level":30,"reqId":"r%s","res":{"statusCode":%s},"msg":"request completed"}\n' $R "$2" $R "$3"; done >> "${O}/applog"; }
  reset() {
    rm -rf "${O}"/q.* "${O}/state" "${O}/msgs" "${O}/beats" "${O}/mail" "${O}/log" "${O}/pgdown" "${O}/nologs"; R=0; echo '{"phone":"9812345678","msg":"OTP verification record generated"}' > "${O}/applog"
    echo '0 0' > "${O}/sos"; echo 0 > "${O}/waiting"; echo 200 > "${O}/code"
    printf 'MemTotal: 1000 kB\nMemAvailable: 500 kB\n' > "${O}/meminfo"
    printf 'TELEGRAM_BOT_TOKEN=1:fake\nTELEGRAM_CHAT_ID=1\nFAIL_AFTER=1\n' > "${O}/alert.env"; }
  obs() { run env PATH="${O}/bin:${PATH}" FIXKARO_STAGING="${M}/st" FIXKARO_ALERT_ENV="${O}/alert.env" FIXKARO_MONITOR_STATE="${O}/state" FIXKARO_MONITOR_LOG="${O}/log" FIXKARO_MONITOR_TEST=1 FIXKARO_MEMINFO="${O}/meminfo" bash "${ROOT}/deploy/staging/monitoring/monitor.sh" "$@"; }
  SQ="'"
  no_pii() { ! grep -rq 9812345678 "${T}/out" "${O}/state" "${O}/log" "${O}/msgs" "${O}/mail" 2>/dev/null; }

  reset; req 9 /api/v1/bookings 500; req 2 /api/v1/auth/verify-otp 401; obs --status
  expect 'monitor: under every limit is ok (control)' 0 --has 'server errors 9' --has 'OTP send failed 0, refused 2' --has 'memory 50%' --has 'no booking waiting' --has 'no new SOS'
  reset; req 10 /api/v1/bookings 503; obs --status; expect 'monitor: a burst of 5xx fails' 1 --has '10 server errors (5xx)'
  reset; for i in 1 2 3; do echo '{"level":50,"reqId":"x","msg":"OTP SMS could not be sent"}' >> "${O}/applog"; done; obs --status
  expect 'monitor: unsent OTPs fail' 1 --has '3 SMS not sent'
  reset; req 20 /api/v1/auth/verify-otp 401; obs --status; expect 'monitor: many refused OTP logins fail' 1 --has '20 logins refused'
  reset; req 3 /api/v1/payments/verify 400; req 5 /api/v1/bookings 400; obs --status; expect 'monitor: failed payment requests fail, other 4xx do not count' 1 --has '3 failed payment requests'
  check 'monitor: no log line or phone number is printed or stored' 'no_pii'
  reset; : > "${O}/nologs"; obs --status; expect 'monitor: an unreadable backend log is never ok' 1 --has 'backend log unreadable' --not 'ok server errors'
  reset; echo 2 > "${O}/waiting"; obs --status; expect 'monitor: a booking without a worker fails' 1 --has '2 booking(s) due within 2 hours without a worker'
  reset; : > "${O}/pgdown"; obs --status; expect 'monitor: a silent database is never ok' 1 --has 'database did not answer' --not 'no booking waiting' --not 'no new SOS'
  reset; printf 'MemTotal: 1000 kB\nMemAvailable: 40 kB\n' > "${O}/meminfo"; obs --status; expect 'monitor: full memory fails' 1 --has 'memory 96% used'
  reset; echo '1 4102444800.5' > "${O}/sos"; echo 500 > "${O}/code"; obs
  check 'monitor: an SOS whose alert was not delivered stays unread' '[ "$(cat "${O}/state/sos")" != 4102444800.5 ]'
  echo 200 > "${O}/code"; obs; echo '0 0' > "${O}/sos"; obs; cp "${O}/msgs" "${T}/out"
  check 'monitor: a new SOS is delivered and marked read' '[ "$(cat "${O}/state/sos")" = 4102444800.5 ] && grep -q "SOS raised 1" "${O}/msgs"'
  check 'monitor: an SOS sends no "recovered" message' '! grep -q "RECOVERED sos" "${O}/msgs"'

  reset; mkdir -p "${O}/state"; for i in $(seq 10); do date +%s; done > "${O}/state/sent.log"; echo '1 4102444800.5' > "${O}/sos"; obs; cp "${O}/msgs" "${T}/out" 2>/dev/null
  check 'monitor: an SOS goes out even when the hourly cap is used up' 'grep -q "SOS raised 1" "${O}/msgs"'
  reset; echo 'MAX_5XX=50' >> "${O}/alert.env"; req 12 /api/v1/bookings 500; obs --status; expect 'monitor: MAX_5XX from alert.env is applied' 0 --has 'ok server errors 12'
  reset; req 3 /api/v1/payments/create-order 502; obs --status; expect 'monitor: failed order creation is a payment failure' 1 --has '3 failed payment requests'
  reset; req 3 /api/v1/payments/razorpay/webhook 400; req 3 /api/v1/payments/verify 401; obs --status; expect 'monitor: outsiders cannot raise a payment alert' 0 --has 'ok payment failures 0'
  reset; obs --status
  check 'monitor: waiting means a near slot, never a test booking' 'grep -q "NOT is_test_booking" "${O}/q.waiting" && grep -qF "scheduled_start_time < now() + interval ${SQ}2 hours${SQ}" "${O}/q.waiting" && grep -qF "scheduled_start_time > now() - interval ${SQ}24 hours${SQ}" "${O}/q.waiting"'
  reset; echo 1 > "${O}/waiting"; obs; obs; one="$(grep -c 'waiting:' "${O}/msgs")"; echo 2 > "${O}/waiting"; obs; two="$(grep -c 'waiting:' "${O}/msgs")"; cp "${O}/msgs" "${T}/out"
  check 'monitor: one more waiting booking alerts again at once, the same number does not' '[ "${one}" = 1 ] && [ "${two}" = 2 ]'
  reset; for n in 3 1 2; do echo $n > "${O}/waiting"; obs; done; cp "${O}/msgs" "${T}/out"
  check 'monitor: a rise after a drop alerts again' '[ "$(grep -c "waiting:" "${O}/msgs")" = 2 ]'
  reset; obs --digest
  check 'digest: completed and cancelled use their own times, without test bookings' 'grep -q "completed_at > now()" "${O}/q.digest" && grep -q "cancelled_at > now()" "${O}/q.digest" && grep -q "NOT is_test_booking" "${O}/q.digest"'
  reset; req 4 /api/v1/bookings 500; echo 1 > "${O}/waiting"; obs --digest; cp "${O}/msgs" "${T}/msg" 2>/dev/null
  check 'digest: sends what is wrong now and the last 24 h as counts' '[ "${RC}" = 0 ] && grep -q "without a worker" "${T}/msg" && grep -q "server errors 4" "${T}/msg" && grep -q "bookings 12 new, 9 completed, 1 cancelled" "${T}/msg" && grep -q "open tickets 2" "${T}/msg" && no_pii'
  reset; : > "${O}/pgdown"; : > "${O}/nologs"; obs --digest; cp "${O}/msgs" "${T}/msg"
  check 'digest: unreadable sources are said so, not shown as zero' 'grep -q "backend log unreadable" "${T}/msg" && grep -q "database did not answer" "${T}/msg" && ! grep -q "bookings 0 new" "${T}/msg"'
  reset; echo 500 > "${O}/code"; obs --digest; expect 'digest: not delivered is a failure' 1 --has 'digest FAILED' --not 'digest sent'
  reset; : > "${O}/alert.env"; obs --digest; expect 'digest: with no channel configured it is off, not broken' 0 --has 'no alert channel configured'
  check 'digest: ... and nothing was sent' '[ ! -e "${O}/msgs" ]'
  reset; printf 'SMTP_URL=smtps://smtp.example:465\nALERT_EMAIL_TO=a@example.com\n' > "${O}/alert.env"; obs --digest
  check 'digest: the email subject is one line' '[ "$(sed -n 3p "${O}/mail" | tr -d "\r")" = "Subject: [FixKaro box] daily digest" ] && [ -z "$(sed -n 4p "${O}/mail" | tr -d "\r")" ]'
  reset; obs; check 'monitor: no heartbeat unless configured' '[ ! -e "${O}/beats" ]'
  reset; echo 'HEARTBEAT_URL=https://hc.example/ping/zzSECRET' >> "${O}/alert.env"; obs
  check 'monitor: a configured heartbeat is pinged and its address stays out of the log' 'grep -q "hc.example/ping/zzSECRET" "${O}/beats" && ! grep -q zzSECRET "${O}/log"'
  I="${ROOT}/deploy/staging/monitoring/install_monitoring.sh"
  check 'install: the daily digest runs the digest and its timer is enabled' 'grep -q "^ExecStart=/bin/bash /usr/local/lib/fixkaro-monitor/monitor.sh --digest$" "$I" && grep -q "^systemctl enable --now .*fixkaro-digest.timer" "$I"'
fi

# ---------------------------------------------------------------------------------------------------------------
if want bootstrap; then
  G="${T}/bs"; mkdir -p "${G}"
  sed -n '/^say "Go\/no-go checks/,$p' "${ROOT}/deploy/staging/bootstrap_server.sh" > "${G}/tail.sh"
  cat > "${G}/h.sh" <<'EOF'
set -Eeuo pipefail
say() { echo "== $*"; }; ok() { echo "OK    $*"; }; warn() { echo "WARN  $*"; }
get_env() { case "$1" in TRUST_PROXY) echo 1;; NODE_ENV) echo production;; DATA_ENCRYPTION_KEY) head -c 32 /dev/zero | base64;; JWT_SECRET) printf 'x%.0s' $(seq 40);; esac; }
stat() { echo 600; }
STATE_DIR="$PWD"; : > firewall_confirmed; : > staging.env; : > backup.env
DOMAIN=fixkaro-sim.in; MODE=staging; PAYMENT=cash; APP_DIR="$PWD"; STAGING="$PWD"; DUMP=x; RESTORE_RESULT=passed
EOF
  bs() { ( cd "${G}" && { cat h.sh; echo "MONITORING=$2; SMOKE_RC=$1"; cat tail.sh; } > case.sh && bash case.sh ) > "${T}/out" 2>&1; RC=$?; }
  bs skipped ok; expect 'bootstrap: skipped smoke test is NOT COMPLETE (2)' 2 --has 'NOT COMPLETE' --not 'and the smoke test passed'
  bs 0 FAILED;   expect 'bootstrap: monitoring not installed is NO-GO' 1 --has 'NO-GO: monitoring installed'
  bs 0 ok;       expect 'bootstrap: everything run and fine passes (control)' 0 --has 'and the smoke test passed'
fi

# ---------------------------------------------------------------------------------------------------------------
if want gonogo; then
  N="${T}/gn"; mkdir -p "${N}/scripts/release" "${N}/scripts/staging"
  cp "${ROOT}/scripts/release/go_nogo.ps1" "${N}/scripts/release/"
  stub() { printf 'param([Parameter(ValueFromRemainingArguments=$true)]$rest)\n%s\n' "$2" > "$1"; }
  gn() { run ps "$(win "${N}/scripts/release/go_nogo.ps1")" -ApiBaseUrl "$1" -WebUrl "$1" -AdminUrl "$1" -ServerRestoreTested "$(date +%F)" -ServerEnvChecked -CheckTimeoutSeconds "$2"; }
  # The script reads the required fixes from origin/main, so the tree under test is a repo with a local "origin"
  gg() { git -C "${N}" -c user.email=t@example.invalid -c user.name=t "$@"; }
  merged() { local s c; s=$(gg commit-tree "HEAD^{tree}" -p "${BASE}" -m "side $1"); c=$(gg commit-tree "HEAD^{tree}" -p HEAD -p "$s" -m "Merge pull request #$1 from o/$2"); gg reset -q --soft "$c"; }
  publish() { gg push -qf origin HEAD:refs/heads/main; }
  git init -q --bare "${T}/gn-origin.git"; git init -q "${N}"; gg remote add origin "$(win "${T}/gn-origin.git")"
  gg commit -q --allow-empty -m base; BASE=$(gg rev-parse HEAD)
  ALL='113:fix-v3 131:authz 135:utr 139:codex-worker 137:config 129:deploy 142:customer 141:admin 122:fixes5 160:flutter-review11-admin 161:backend-payments-retry-gate'
  mainwith() { gg reset -q --soft "${BASE}"; local p; for p in "$@"; do merged "${p%%:*}" "${p#*:}"; done; publish; }
  without() { local p; for p in ${ALL}; do [ "${p%%:*}" = "$1" ] || printf '%s ' "$p"; done; }
  mainwith ${ALL}
  stub "${N}/scripts/staging/smoke.ps1" 'exit 0'
  stub "${N}/scripts/release/preflight_release.ps1" 'exit 2'
  gn https://staging-api.fixkaro-sim.in 60; expect 'go_nogo: preflight with skipped checks is NO-GO' 1 --has 'NO-GO' --not 'GO (READ-ONLY)'
  stub "${N}/scripts/release/preflight_release.ps1" 'exit 0'
  stub "${N}/scripts/staging/smoke.ps1" 'Start-Sleep -Seconds 60; exit 0'
  gn https://staging-api.fixkaro-sim.in 8; expect 'go_nogo: a check that times out is NO-GO' 1 --has 'timed out' --has 'NO-GO'
  stub "${N}/scripts/staging/smoke.ps1" 'exit 2'
  gn http://127.0.0.1:9 60; expect 'go_nogo: local run (TLS skipped) is INCOMPLETE, never GO' 2 --has 'INCOMPLETE' --not 'GO (local' --not 'This GO did'
  stub "${N}/scripts/staging/smoke.ps1" 'exit 0'
  gn https://staging-api.fixkaro-sim.in 60; expect 'go_nogo: all checks fine gives GO (control)' 0 --has 'GO (READ-ONLY)'
  run ps "$(win "${N}/scripts/release/go_nogo.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -WebUrl https://staging-api.fixkaro-sim.in -AdminUrl https://staging-api.fixkaro-sim.in -ServerRestoreTested "$(date -d '30 days ago' +%F)" -ServerEnvChecked
  expect 'go_nogo: a 30 day old restore test is NO-GO' 1 --has 'older than 7 days' --has 'NO-GO'
  run ps "$(win "${N}/scripts/release/go_nogo.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -WebUrl https://staging-api.fixkaro-sim.in -AdminUrl https://staging-api.fixkaro-sim.in -ServerRestoreTested "$(date +%F)" -ServerEnvChecked -ExpectMode staging
  expect 'go_nogo: a staging GO exits 2, not 0' 2 --has 'NOT for real users'
  mkdir -p "${N}/scripts/dev"; stub "${N}/scripts/dev/pilot_check.ps1" 'Write-Host "BOOKING RUN STARTED"; exit 0'
  run ps "$(win "${N}/scripts/release/go_nogo.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -WebUrl https://staging-api.fixkaro-sim.in -AdminUrl https://staging-api.fixkaro-sim.in -ServerRestoreTested "$(date +%F)" -ServerEnvChecked -AllowWrites -Phone +919000000001 < /dev/null
  expect 'go_nogo: writing on a staging-api host needs the host confirmed' 1 --has 'was not confirmed' --not 'BOOKING RUN STARTED'
  run ps "$(win "${N}/scripts/release/go_nogo.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -WebUrl https://staging.fixkaro-sim.in -ServerRestoreTested "$(date +%F)"
  expect 'go_nogo: admin site not given is NO-GO' 1 --has 'missing -AdminUrl' --has 'NO-GO'

  gn https://staging-api.fixkaro-sim.in 60; expect 'go_nogo: a missing blockers file is said, result unchanged' 0 --has 'KNOWN_BLOCKERS.txt is missing' --has 'GO (READ-ONLY)'
  mkdir -p "${N}/docs/pilot-ops"; printf '# a comment\r\n\r\n#999 sample blocker one\r\n' > "${N}/docs/pilot-ops/KNOWN_BLOCKERS.txt"
  printf 'Plain sample blocker two\r\n' >> "${N}/docs/pilot-ops/KNOWN_BLOCKERS.txt"
  gn https://staging-api.fixkaro-sim.in 60
  expect 'go_nogo: listed blockers are printed, comments are not, result unchanged' 0 --has 'BLOCKER  #999 sample blocker one' --has 'BLOCKER  Plain sample blocker two' --has '2 listed' --not 'a comment' --has 'GO (READ-ONLY)'
  check 'go_nogo: the blockers are the first section' '[ "$(grep -m1 "^=== " "${T}/out" | tr -d "\r")" = "=== Known blockers (hand-kept list, not checked) ===" ]'
  printf '# nothing open\r\n' > "${N}/docs/pilot-ops/KNOWN_BLOCKERS.txt"; gn https://staging-api.fixkaro-sim.in 60
  expect 'go_nogo: an empty list says none' 0 --has '(none listed)' --not 'BLOCKER  '
  # ---- required fixes computed from origin/main
  G='https://staging-api.fixkaro-sim.in'
  mainwith ${ALL}; gn "$G" 60; expect 'go_nogo fixes: all merged says MERGED and GO' 0 --has 'MERGED      #129' --not 'NOT MERGED' --has 'GO (READ-ONLY)'
  for n in 113 131 135 137 129 142 141 122; do
    mainwith $(without $n); gn "$G" 60; expect "go_nogo fixes: #$n not merged is NO-GO" 1 --has "NOT MERGED  #$n" --has 'required fixes: 1 NOT MERGED' --has 'NO-GO'
  done
  mainwith $(without 139); gn "$G" 60; expect 'go_nogo fixes: neither #139 nor #133 is NO-GO' 1 --has 'NOT MERGED  #139 worker app' --has 'required fixes: 2 NOT MERGED'
  mainwith $(without 139) 133:p0; gn "$G" 60; expect 'go_nogo fixes: #133 satisfies the offline OTP fix, not the other #139 line' 1 --has 'MERGED      #139 worker app' --has 'NOT MERGED  #139 worker release'
  mainwith $(without 160); gn "$G" 60; expect 'go_nogo fixes: the review 11 rest branch missing is NO-GO' 1 --has 'NOT MERGED  review 11 #124-3'
  mainwith $(without 161); gn "$G" 60; expect 'go_nogo fixes: the payments retry branch missing is NO-GO' 1 --has 'NOT MERGED  payments/retry' --has 'required fixes: 1 NOT MERGED'
  mainwith $(without 160) 160:flutter-review11-admin-notes; gn "$G" 60; expect 'go_nogo fixes: a look-alike branch name does not count' 1 --has 'NOT MERGED  review 11 #124-3'
  mainwith $(without 129) 1290:other; gn "$G" 60; expect 'go_nogo fixes: #1290 is not #129' 1 --has 'NOT MERGED  #129'
  mainwith ${ALL} 170:revert-129-deploy; gn "$G" 60; expect 'go_nogo fixes: a reverted PR is NOT MERGED' 1 --has 'NOT MERGED  #129' --has 'required fixes: 1 NOT MERGED'
  mainwith ${ALL}; gg commit -q --allow-empty -m 'Revert "Merge pull request #129 from o/deploy"'; publish
  gn "$G" 60; expect 'go_nogo fixes: a revert made straight on main is NOT MERGED' 1 --has 'NOT MERGED  #129' --has 'required fixes: 1 NOT MERGED'
  # merged only into another branch that main then took in: not on main's own line
  mainwith $(without 129); gg switch -qc side; merged 129 deploy; SIDE=$(gg rev-parse HEAD); gg switch -q - ; gg reset -q --soft "$(gg commit-tree 'HEAD^{tree}' -p HEAD -p "${SIDE}" -m 'Merge pull request #171 from o/side')"; publish
  gn "$G" 60; expect 'go_nogo fixes: a merge that is not on the main line does not count' 1 --has 'NOT MERGED  #129'
  mainwith $(without 129); merged 129 deploy   # merged here but never pushed
  gn "$G" 60; expect 'go_nogo fixes: only origin/main counts, not the local branch' 1 --has 'NOT MERGED  #129'
  mainwith ${ALL}; gg remote set-url origin "$(win "${T}/gn-no-such.git")"
  gn "$G" 60; expect 'go_nogo fixes: a failed fetch is state unknown and NO-GO, even with a good old origin/main' 1 --has 'state unknown' --has 'NO-GO' --not 'MERGED      #' --not 'GO (READ-ONLY)'
  gg remote set-url origin "$(win "${T}/gn-origin.git")"
  check 'go_nogo: the real blockers file has lines to print and is ASCII' 'grep -qvE "^#( |$)" "${ROOT}/docs/pilot-ops/KNOWN_BLOCKERS.txt" && ! LC_ALL=C grep -q "[^ -~[:space:]]" "${ROOT}/docs/pilot-ops/KNOWN_BLOCKERS.txt"'

  run ps "$(win "${ROOT}/scripts/release/preflight_release.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -SkipNetwork
  if [ "${RC}" != 0 ] && grep -qF 'SKIP  server settings and secrets' "${T}/out" && ! grep -qF 'READY. Build with' "${T}/out"; then ok 'preflight: server settings not checked is never READY'; else bad 'preflight: unchecked server settings accepted'; fi
  S="${T}/ssh"; mkdir -p "${S}"
  cat > "${S}/ssh.js" <<'EOF'
const cmd = process.argv[process.argv.length - 1]; const nonce = (cmd.match(/--proof ([0-9a-f]{32})/) || [])[1];
const m = process.env.FAKE_SSH || 'good';
if (m === 'down') process.exit(255);
if (m === 'hang') { setTimeout(() => {}, 60000); return; }
console.log('SERVER ENV OK');
if (m !== 'noproof') console.log(`SERVER-ENV-PROOF v1 nonce=${m === 'stale' ? '0'.repeat(32) : nonce} api=${m === 'otherhost' ? 'staging-api.other.in' : 'staging-api.fixkaro-sim.in'} mode=${m === 'staging' ? 'staging' : 'pilot'} commit=abc1234`);
if (m === 'twice') console.log(`SERVER-ENV-PROOF v1 nonce=${nonce} api=staging-api.fixkaro-sim.in mode=pilot commit=abc1234`);
if (m === 'rcbad') process.exit(1);
EOF
  printf '@echo off\r\nnode "%%~dp0ssh.js" %%*\r\n' > "${S}/ssh.cmd"
  proof() { run env PATH="${S}:${PATH}" FAKE_SSH="$1" powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${ROOT}/scripts/release/preflight_release.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -SkipNetwork -ServerEnvChecked "${@:2}"; }
  for m in down noproof stale otherhost staging twice rcbad hang; do
    proof "${m}" -SshTimeoutSeconds 8
    if grep -qF 'FAIL  server settings and secrets' "${T}/out" && [ "${RC}" != 0 ]; then ok "preflight proof: '${m}' server answer is refused"; else bad "preflight proof: '${m}' accepted"; fi
  done
  run env PATH="${S}:${PATH}" powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${ROOT}/scripts/release/preflight_release.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in@evil.other.in -SkipNetwork -ServerEnvChecked
  if grep -qF 'FAIL  server settings and secrets' "${T}/out"; then ok 'preflight proof: a URL with user@ is refused'; else bad 'preflight proof: user@ URL accepted'; fi
  proof good; if grep -qF 'PASS  server settings and secrets' "${T}/out"; then ok 'preflight proof: a fresh answer from the right host passes (control)'; else bad 'preflight proof: good answer refused'; fi
  printf 'NODE_ENV=production\nJWT_SECRET=zzNOTREALzz\n' > "${T}/full.env"
  run ps "$(win "${ROOT}/scripts/release/preflight_release.ps1")" -ApiBaseUrl https://staging-api.fixkaro-sim.in -SkipNetwork -ServerEnvFile "$(win "${T}/full.env")"
  expect 'preflight: a full server env file is refused' 1 --has 'Delete that copy' --not 'zzNOTREALzz'
fi

# ---------------------------------------------------------------------------------------------------------------
if want build; then
  U="${T}/bu"; mkdir -p "${U}/scripts/release" "${U}/sdk/build-tools/36.0.0" "${U}/apks"
  cp "${ROOT}/scripts/release/build_all.ps1" "${U}/scripts/release/"
  SHA='AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF'
  printf 'exit 0\n' > "${U}/scripts/release/setup_local_secrets.ps1"; printf 'exit 2\n' > "${U}/scripts/release/preflight_release.ps1"
  printf 'exit 0\n' > "${U}/scripts/release/build_apks.ps1"
  : > "${U}/apks/app-customer-release.apk"; : > "${U}/apks/app-worker-release.apk"
  printf '@echo off\r\necho Signer #1 certificate SHA-1 digest: aad93e2dff83cdb5a43be9a4a8aa5563477811af\r\n' > "${U}/sdk/build-tools/36.0.0/apksigner.bat"
  printf '@echo off\r\necho %%3 | findstr customer >nul && (echo package: name=\x27in.fixkaro.customer\x27) || (echo package: name=\x27in.fixkaro.worker\x27)\r\n' > "${U}/sdk/build-tools/36.0.0/aapt.bat"
  run env ANDROID_HOME="$(win "${U}/sdk")" powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${U}/scripts/release/build_all.ps1")" \
    -ApiBaseUrl https://staging-api.fixkaro-sim.in -RazorpayKeyId rzp_test_abc -SkipWeb -ApkDir "$(win "${U}/apks")" -ExpectedSha1 "${SHA}"
  expect 'build_all: skipped preflight checks and web build give INCOMPLETE, never OK' 2 --has 'BUILD_ALL INCOMPLETE' --not 'BUILD_ALL OK'
  run env ANDROID_HOME="$(win "${U}/sdk")" powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${U}/scripts/release/build_all.ps1")" \
    -ApiBaseUrl https://staging-api.fixkaro-sim.in -RazorpayKeyId rzp_test_abc -SkipWeb -ApkDir "$(win "${U}/apks")" -ExpectedSha1 "${SHA}" -ExpectMode staging
  expect 'build_all: a staging run says so and exits 2' 2 --has 'BUILD_ALL STAGING ONLY' --not 'BUILD_ALL OK'
fi

# ---------------------------------------------------------------------------------------------------------------
if want ops; then
  P21=$(freeport); P22=$(freeport); P23=$(freeport); P24=$(freeport); P25=$(freeport)
  P26=$(freeport); P27=$(freeport); P28=$(freeport); P29=$(freeport)
  cat > "${T}/ops.ps1" <<'EOF'
param($Root, $Script, $Port)
$t = ConvertTo-SecureString 'tok-test-zzSECRETzz' -AsPlainText -Force
$a = @{ ApiBaseUrl = "http://127.0.0.1:$Port"; AllowHttpLocal = $true; Token = $t }
if ($Script -eq 'daily') { & (Join-Path $Root 'scripts\ops\pilot_daily.ps1') @a -SkipSmoke *>&1 | Out-String -Width 300 }
else { & (Join-Path $Root 'scripts\ops\kill_switch.ps1') @a -Action stop -ConfirmHost 127.0.0.1 -StateDir (Join-Path $PSScriptRoot 'ksstate') *>&1 | Out-String -Width 300 }
exit $LASTEXITCODE
EOF
  ops() { run ps "$(win "${T}/ops.ps1")" -Root "$(win "${ROOT}")" -Script "$1" -Port "$2"; }
  serve "${FIX}/fake_api.mjs" ${P21} --fault empty-flags
  ops daily ${P21}; expect 'pilot_daily: a flag list without kill switches fails' 1 --has 'nothing was checked' --not 'ALL GOOD'
  serve "${FIX}/fake_api.mjs" ${P22} --fault empty-triggers
  ops daily ${P22}; expect 'pilot_daily: an empty trigger list fails' 1 --has 'holds no triggers' --not 'PASS  no stop trigger'
  serve "${FIX}/fake_api.mjs" ${P26} --fault waiting
  ops daily ${P26}; expect 'pilot_daily: a booking without a worker over 15 minutes fails, by reference only' 1 --has 'over 15 minutes: FK-OLD (' --not 'Secretname' --not '9000000001' --not 'ALL GOOD'
  expect 'pilot_daily: cash points to a screen that exists and to the paper sheet' 1 --has 'Admin > Cash Collection' --has 'DAY1_FOUNDER_SHEET.md section 5' --not 'Admin > Cash reconciliation'
  serve "${FIX}/fake_api.mjs" ${P27} --fault waiting-new
  ops daily ${P27}; expect 'pilot_daily: a booking waiting 2 minutes is not reported' 1 --has 'PASS  no booking without a worker' --not 'over 15 minutes: FK'
  serve "${FIX}/fake_api.mjs" ${P28} --fault waiting-unknown
  ops daily ${P28}; expect 'pilot_daily: a waiting booking of unknown age is never passed' 1 --has 'over 15 minutes: FK-GONE' --not 'PASS  no booking'
  serve "${FIX}/fake_api.mjs" ${P29} --fault no-board-list
  ops daily ${P29}; expect 'pilot_daily: a board answer without a list is not a pass' 1 --has 'holds no list' --not 'PASS  no booking'
  serve "${FIX}/fake_api.mjs" ${P23} --fault drop-after-patch
  ops kill ${P23}; expect 'kill_switch: state that cannot be read back is NOT DONE' 1 --has 'NOT DONE' --not 'DONE: stop applied'
  serve "${FIX}/fake_api.mjs" ${P24} --fault ready-body
  run ps "$(win "${ROOT}/scripts/dev/pilot_check.ps1")" -BaseUrl http://127.0.0.1:${P24} -Staging
  expect 'pilot_check: /ready 200 without a connected database fails' 1 --has 'not with the expected body' --not 'READ-ONLY PASS'
  serve "${FIX}/fake_api.mjs" ${P25}
  run ps "$(win "${ROOT}/scripts/dev/pilot_check.ps1")" -BaseUrl http://127.0.0.1:${P25} -Staging
  expect 'pilot_check: read-only run says INCOMPLETE, not PASS' 2 --has 'INCOMPLETE (read-only)' --not 'READ-ONLY PASS'
fi

# ---------------------------------------------------------------------------------------------------------------
if want evidence; then
  V="${T}/ev"; git init -q --bare "${V}.git"; git -c core.autocrlf=false clone -q "${V}.git" "${V}" 2>/dev/null
  git -C "${V}" config core.autocrlf false; git -C "${V}" config user.email t@t; git -C "${V}" config user.name t
  mkdir -p "${V}/scripts/ci" "${V}/tools/flutter-0.0.1/bin"; cp "${ROOT}"/scripts/ci/{local_evidence.ps1,ci_common.ps1} "${V}/scripts/ci/"
  cp "${ROOT}/.gitleaks.toml" "${V}/"
  echo 0.0.1 > "${V}/scripts/ci/flutter_version.txt"; printf 'tools/\n' > "${V}/.gitignore"
  git -C "${V}" add -A; git -C "${V}" commit -qm base; git -C "${V}" branch -M main; git -C "${V}" push -q origin main 2>/dev/null
  git -C "${V}" switch -qc work; mkdir -p "${V}/backend/prisma"; echo x > "${V}/backend/prisma/schema.prisma"; git -C "${V}" add -A; git -C "${V}" commit -qm prisma
  # PATH without the folder that holds the real gitleaks
  NOLEAKS="$(printf '%s' "${PATH}" | tr ':' '\n' | while read -r d; do [ -e "${d}/gitleaks" ] || [ -e "${d}/gitleaks.exe" ] || printf '%s:' "${d}"; done)"
  ev() { run env PATH="$1" FIXKARO_TOOLS_DIR="$(win "${V}/tools")" powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${V}/scripts/ci/local_evidence.ps1")" -AllowedPaths '**' -ReportDir "$(win "${T}/reports")" "${@:2}"; }
  ev "${NOLEAKS}" -SkipFlutter
  expect 'evidence: gitleaks missing is INCOMPLETE, not PASS' 2 --has 'INCOMPLETE secret scan' --not 'RESULT: PASS'
  expect 'evidence: a Prisma change without migrations is INCOMPLETE' 2 --has 'INCOMPLETE migrations on a fresh database'
  printf '@echo off\r\nif "%%1"=="--version" echo Flutter 0.0.1\r\nexit /b 0\r\n' > "${V}/tools/flutter-0.0.1/bin/flutter.bat"
  ev "${PATH}"
  expect 'evidence: flutter test that reports no tests is not a PASS' 2 --has 'INCOMPLETE flutter test' --not 'RESULT: PASS'
  printf '@echo off\r\nif "%%1"=="--version" echo Flutter 0.0.1\r\nif "%%1"=="test" echo 00:01 +0 ~5: All tests skipped.\r\nexit /b 0\r\n' > "${V}/tools/flutter-0.0.1/bin/flutter.bat"
  ev "${PATH}"
  expect 'evidence: every test skipped is not a PASS' 2 --has 'INCOMPLETE flutter test'
  mkdir -p "${V}/backend/node_modules" "${T}/npm"; echo 'backend/node_modules/' >> "${V}/.git/info/exclude"
  printf '@echo off\r\nexit /b 0\r\n' > "${T}/npm/npx.cmd"; cp "${T}/npm/npx.cmd" "${T}/npm/npm.cmd"
  # fake npx: no test process and no database is ever started
  run env PATH="${T}/npm:${PATH}" FIXKARO_TOOLS_DIR="$(win "${V}/tools")" DATABASE_URL=postgresql://u:p@localhost:5432/fixkaro_test_b CI= powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${V}/scripts/ci/local_evidence.ps1")" -AllowedPaths '**' -ReportDir "$(win "${T}/reports")" -SkipFlutter -BackendOwner
  expect 'evidence: a backend run that counts no test is not a PASS' 2 --has 'no passed test counted' --not 'RESULT: PASS'
  ev "${PATH}" -TimeoutMinutes 0
  expect 'evidence: a step that times out is a FAIL' 1 --has 'TIMED OUT after 0 minutes' --has 'RESULT: FAIL' --not 'RESULT: PASS'
  G="${T}/gl"; mkdir -p "${G}"; printf '@echo off\r\necho x> "%s\\dirt.txt"\r\necho 1 commits scanned. 1>&2\r\nexit /b 0\r\n' "$(win "${V}")" > "${G}/gitleaks.cmd"
  ev "${G}:${NOLEAKS}" -SkipFlutter
  expect 'evidence: a tree that changes during the run fails' 1 --has 'clean tree at the end' --not 'RESULT: PASS'
  rm -f "${V}/dirt.txt"
  rm -rf "${V}/backend/node_modules"   # left by the backend case above: typecheck must not run here
  git -C "${V}" commit -q --allow-empty -m second; echo y > "${V}/y.md"; git -C "${V}" add -A; git -C "${V}" commit -qm third
  printf '@echo off\r\necho 1 commits scanned. 1>&2\r\nexit /b 0\r\n' > "${G}/gitleaks.cmd"
  ev "${G}:${NOLEAKS}" -SkipFlutter
  expect 'evidence: gitleaks scanning fewer commits than expected is INCOMPLETE' 2 --has 'INCOMPLETE secret scan' --not 'RESULT: PASS'
  run env PATH="${PATH}" powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${V}/scripts/ci/local_evidence.ps1")" -AllowedPaths '**' -ReportDir "$(win "${V}/inside")"
  expect 'evidence: -ReportDir inside the repo is refused before any check' 1 --has 'RESULT: FAIL' --not 'origin/main merged'
fi

# ---------------------------------------------------------------------------------------------------------------
if want workflow; then
  W="${T}/wf"; mkdir -p "${W}"; git -C "${W}" init -q
  sed -n "/node <<'EOF'/,/^          EOF/p" "${ROOT}/docs/pilot-ops/ci.yml.proposed" | sed '1d;$d' | sed 's/^          //' > "${T}/pat.js"
  echo ok > "${W}/a.md"; git -C "${W}" add -A
  ( cd "${W}" && node "${T}/pat.js" ) > "${T}/out" 2>&1; RC=$?; expect 'ci.yml.proposed: clean tree passes (control)' 0
  echo X=1 > "${W}/.env.staging"; git -C "${W}" add -f .env.staging
  ( cd "${W}" && node "${T}/pat.js" ) > "${T}/out" 2>&1; RC=$?; expect 'ci.yml.proposed: a tracked .env file fails' 1 --has 'tracked .env file'
fi

# ---------------------------------------------------------------------------------------------------------------
if want cloud; then
  C="${T}/cl"; mkdir -p "${C}/bin" "${C}/keys"
  cp "${FIX}/fake_aws.js" "${C}/bin/aws.js"; printf '@echo off\r\nnode "%%~dp0aws.js" %%*\r\n' > "${C}/bin/aws.cmd"
  printf '@echo off\r\nnode "%%~dp0keygen.js" %%*\r\n' > "${C}/bin/ssh-keygen.cmd"
  echo "const fs=require('fs');const a=process.argv.slice(2);const f=a[a.indexOf('-f')+1];fs.writeFileSync(f,'fake');fs.writeFileSync(f+'.pub','ssh-rsa AAAAfake x\n');" > "${C}/bin/keygen.js"
  cloud() {  # cloud SCRIPT STDIN ENVASSIGNMENT ARGS...
    local sc="$1" input="$2" extra="$3"; shift 3
    printf "${input}" | env FAKE_DIR="$(win "${C}")" PATH="${C}/bin:${PATH}" AWS_CONFIG_FILE="${C}/none" AWS_SHARED_CREDENTIALS_FILE="${C}/none" ${extra} \
      powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${ROOT}/scripts/cloud/${sc}")" "$@" > "${T}/out" 2>&1; RC=$?
  }
  fresh() { rm -f "${C}/state.json" "${C}/calls.log"; rm -f "${C}"/keys/*; }
  CONFIRM='9012\nap-south-1\nfixkaro-test\n'
  CREATE=(-SshCidr 203.0.113.7/32 -InstanceName fixkaro-test -KeyDir "$(win "${C}/keys")" -Apply)
  fresh; cloud lightsail_create.ps1 "${CONFIRM}" FAKE_EMPTY=get-instances "${CREATE[@]}"
  expect 'create: an empty aws answer stops (state unknown)' 1 --has 'current state is unknown'
  fresh; cloud lightsail_create.ps1 "${CONFIRM}" FAKE_IGNORE=attach-static-ip "${CREATE[@]}"
  expect 'create: static IP that did not attach is not success' 1 --has 'NOT attached' --not 'Public IP'
  fresh; cloud lightsail_create.ps1 "${CONFIRM}" FAKE_X=1 "${CREATE[@]}"
  expect 'create: full run succeeds (control)' 0 --has 'Public IP'
  cloud lightsail_destroy.ps1 'fixkaro-test\nfixkaro-test\n' FAKE_IGNORE=delete-instance -InstanceName fixkaro-test -DeleteWaitMinutes 0 -Apply
  expect 'destroy: instance still there is not success' 1 --has 'still exists' --not 'confirmed: the instance is gone'
  fresh; cloud lightsail_destroy.ps1 '' FAKE_X=1 -InstanceName fixkaro-tset -Apply
  expect 'destroy: a mistyped name with -Apply is not success' 1 --has 'nothing was deleted'
  foreign() { fresh; echo '{"instances":[{"name":"fixkaro-test","state":{"name":"running"},"tags":[],"bundleId":"small_3_1","blueprintId":"ubuntu_24_04","isStaticIp":false,"addOns":[]}],"ips":[],"keys":[],"snaps":[],"ports":{},"budgets":[]}' > "${C}/state.json"; }
  untouched() { ! grep -qE '^lightsail (create|put|import|allocate|attach|enable|delete|release)' "${C}/calls.log"; }
  foreign; cloud lightsail_create.ps1 "${CONFIRM}" FAKE_X=1 "${CREATE[@]}"
  expect 'create: a server without the managed tag is not touched' 1 --has 'was not created by this script'
  foreign; cloud lightsail_destroy.ps1 'fixkaro-test\nfixkaro-test\n' FAKE_X=1 -InstanceName fixkaro-test -Apply
  expect 'destroy: a server without the managed tag is not deleted' 1 --has 'no tag fixkaro=managed'
  check 'destroy: ... and nothing was changed' untouched
  fresh; cloud lightsail_create.ps1 "${CONFIRM}" FAKE_X=1 "${CREATE[@]}" -ExpectAccountLast4 0000
  check 'create: the wrong AWS account is refused before any change' '[ "${RC}" != 0 ] && grep -q 0000 "${T}/out" && untouched'
  fresh; cloud lightsail_create.ps1 "${CONFIRM}" FAKE_X=1 "${CREATE[@]}"; : > "${C}/calls.log"
  cloud lightsail_destroy.ps1 'fixkaro-test\nfixkaro-test\n' FAKE_SNAP=error -InstanceName fixkaro-test -SnapshotWaitMinutes 0 -Apply
  expect 'destroy: a failed snapshot stops the delete' 1 --has 'the snapshot failed'
  fresh; cloud budget_alert.ps1 '9012\n' FAKE_NO_EMPTY_LIST=1 -Email ops@fixkaro-sim.in -Apply
  expect 'budget: an empty answer for "no budgets" still allows the first one' 0 --has 'created.'
  fresh; cloud budget_alert.ps1 '9012\n' FAKE_X=1 -Email ops@fixkaro-sim.in -Apply
  expect 'budget: create and verify (control)' 0 --has 'created.'
  cloud budget_alert.ps1 '' FAKE_X=1 -Email other@fixkaro-sim.in -AmountUsd 50 -Apply
  expect 'budget: an existing budget that does not alert you is not success' 1 --has 'does not do what you asked'
  fresh; cloud budget_alert.ps1 '9012\n' FAKE_IGNORE=create-budget -Email ops@fixkaro-sim.in -Apply
  expect 'budget: a budget that is not there afterwards is not "created"' 1 --has 'not listed' --not 'created. AWS'
fi

finish "fail-closed tests"
