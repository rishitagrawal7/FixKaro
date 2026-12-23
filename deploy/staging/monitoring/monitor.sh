#!/usr/bin/env bash
# FixKaro staging monitor. Run as root by the fixkaro-monitor systemd timer, every minute.
#   monitor.sh                 run all checks, alert on change (rate-limited), recovery message when fixed
#   monitor.sh --self-test     send one test message through every configured channel (weekly timer)
#   monitor.sh --status        print the checks once, send nothing
# Settings: /etc/fixkaro/alert.env (root, 600). Staging folder: FIXKARO_STAGING (set by the unit).
# Never prints or logs a token, password or staging.env value.
set -uo pipefail
set +x
umask 077

ALERT_ENV="${FIXKARO_ALERT_ENV:-/etc/fixkaro/alert.env}"
STATE="${FIXKARO_MONITOR_STATE:-/var/lib/fixkaro-monitor}"
LOG="${FIXKARO_MONITOR_LOG:-/var/log/fixkaro-monitor.log}"
STAGING="${FIXKARO_STAGING:?FIXKARO_STAGING not set}"
MODE="${1:-run}"
mkdir -p "${STATE}"; chmod 700 "${STATE}"
log() { printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" >> "${LOG}"; }

# ---- settings (root-only file; refuse anything looser) --------------------------------------------------------
TELEGRAM_BOT_TOKEN=""; TELEGRAM_CHAT_ID=""; SMTP_URL=""; SMTP_USER=""; SMTP_PASSWORD=""; ALERT_EMAIL_FROM=""; ALERT_EMAIL_TO=""
DISK_WARN_PCT=80; CERT_WARN_DAYS=14; BACKUP_MAX_AGE_HOURS=26; FAIL_AFTER=2; REALERT_MINUTES=60; MAX_ALERTS_PER_HOUR=10
if [ -f "${ALERT_ENV}" ]; then
  mode="$(stat -c %a "${ALERT_ENV}")"; owner="$(stat -c %u "${ALERT_ENV}")"
  if [ $(( 8#${mode} & 8#077 )) -ne 0 ] || { [ "${owner}" != 0 ] && [ -z "${FIXKARO_MONITOR_TEST:-}" ]; }; then
    log "refusing ${ALERT_ENV}: mode ${mode}, owner uid ${owner} (must be root, 600)"; echo "FAIL ${ALERT_ENV} must be owned by root with mode 600"; exit 1
  fi
  # Only known keys, read as plain values (the file is never executed)
  while IFS='=' read -r k v; do
    case "${k}" in
      TELEGRAM_BOT_TOKEN|TELEGRAM_CHAT_ID|SMTP_URL|SMTP_USER|SMTP_PASSWORD|ALERT_EMAIL_FROM|ALERT_EMAIL_TO|DISK_WARN_PCT|CERT_WARN_DAYS|BACKUP_MAX_AGE_HOURS|FAIL_AFTER|REALERT_MINUTES|MAX_ALERTS_PER_HOUR)
        v="${v%$'\r'}"; v="${v#\"}"; v="${v%\"}"; printf -v "${k}" '%s' "${v}";;
    esac
  done < <(grep -E '^[A-Z_]+=' "${ALERT_ENV}")
fi
for n in DISK_WARN_PCT CERT_WARN_DAYS BACKUP_MAX_AGE_HOURS FAIL_AFTER REALERT_MINUTES MAX_ALERTS_PER_HOUR; do
  [[ "${!n}" =~ ^[0-9]+$ ]] || { log "bad ${n}"; exit 1; }
done
HOST="$(hostname -s)"
DOMAIN="$(awk 'index($0,"STAGING_DOMAIN=")==1{print substr($0,16); exit}' "${STAGING}/staging.env" 2>/dev/null)"
API_HOST="staging-api.${DOMAIN}"

# ---- sending (secrets go to curl through stdin config, never on its command line) ----------------------------
cfg_quote() { local v="${1//\\/\\\\}"; printf '%s' "${v//\"/\\\"}"; }   # escape \ and " for curl's config syntax
send() {  # send TEXT -> 0 if at least one channel accepted it
  local text="[FixKaro ${HOST}] $1" sent=1
  if [ -n "${TELEGRAM_BOT_TOKEN}" ] && [ -n "${TELEGRAM_CHAT_ID}" ]; then
    if printf 'url = "https://api.telegram.org/bot%s/sendMessage"\n' "$(cfg_quote "${TELEGRAM_BOT_TOKEN}")" \
        | curl -sS --max-time 15 -o /dev/null -w '%{http_code}' -K - --data-urlencode "chat_id=${TELEGRAM_CHAT_ID}" --data-urlencode "text=${text}" \
        | grep -q '^200$'; then sent=0; else log "telegram send failed"; fi
  fi
  if [ -n "${SMTP_URL}" ] && [ -n "${ALERT_EMAIL_TO}" ]; then
    local from="${ALERT_EMAIL_FROM:-${SMTP_USER}}"
    if printf 'From: %s\r\nTo: %s\r\nSubject: %s\r\n\r\n%s\r\n' "${from}" "${ALERT_EMAIL_TO}" "${text:0:120}" "${text}" > "${STATE}/mail.txt" &&
       printf 'url = "%s"\nuser = "%s:%s"\n' "$(cfg_quote "${SMTP_URL}")" "$(cfg_quote "${SMTP_USER}")" "$(cfg_quote "${SMTP_PASSWORD}")" \
        | curl -sS --max-time 30 -K - --ssl-reqd --mail-from "${from}" --mail-rcpt "${ALERT_EMAIL_TO}" --upload-file "${STATE}/mail.txt" >/dev/null 2>&1; then
      sent=0
    else log "email send failed"; fi
    rm -f "${STATE}/mail.txt"
  fi
  [ "${sent}" -eq 0 ] || log "no channel delivered: ${1:0:80}"
  return "${sent}"
}

# At most MAX_ALERTS_PER_HOUR messages per rolling hour; one "suppressed" note when the cap is hit
rate_ok() {
  local now cutoff; now="$(date +%s)"; cutoff=$(( now - 3600 ))
  touch "${STATE}/sent.log"
  awk -v c="${cutoff}" '$1 >= c' "${STATE}/sent.log" > "${STATE}/sent.tmp"; mv "${STATE}/sent.tmp" "${STATE}/sent.log"
  [ "$(wc -l < "${STATE}/sent.log")" -lt "${MAX_ALERTS_PER_HOUR}" ]
}
notify() {  # notify TEXT
  local delivered=1
  log "ALERT $1"
  if rate_ok; then
    rm -f "${STATE}/suppressed"
    if send "$1"; then date +%s >> "${STATE}/sent.log"; delivered=0; fi
  elif [ ! -f "${STATE}/suppressed" ]; then
    : > "${STATE}/suppressed"; send "alert limit (${MAX_ALERTS_PER_HOUR}/hour) reached: further alerts this hour go only to ${LOG}" || true
  fi
  return "${delivered}"   # 0 only when this message actually left the server
}

if [ "${MODE}" = --self-test ]; then
  if send "weekly self-test: the alert path works (no action needed). Checks: health, ready, disk, containers, certificate, backups."; then
    log "self-test sent"; echo "self-test sent"; exit 0
  fi
  log "self-test FAILED: no channel delivered"; echo "self-test FAILED: no channel delivered (see ${LOG})"; exit 1
fi

# ---- checks: each prints "ok|fail <message>" -------------------------------------------------------------------
c_health() {
  [ -n "${DOMAIN}" ] || { echo "fail STAGING_DOMAIN unreadable"; return; }
  curl -fsS --max-time 10 --resolve "${API_HOST}:443:127.0.0.1" "https://${API_HOST}/health" 2>/dev/null | grep -q '"status":"ok"' \
    && echo "ok /health" || echo "fail /health does not answer ok through Caddy"
}
c_ready() {
  curl -fsS --max-time 10 --resolve "${API_HOST}:443:127.0.0.1" "https://${API_HOST}/ready" 2>/dev/null | grep -q '"database":"connected"' \
    && echo "ok /ready" || echo "fail /ready not ready (database down or a migration missing)"
}
c_disk() {
  local pct; pct="$(df -P / | awk 'NR==2 { sub("%","",$5); print $5 }')"
  [ "${pct}" -lt "${DISK_WARN_PCT}" ] && echo "ok disk ${pct}%" \
    || echo "fail disk ${pct}% used (warn at ${DISK_WARN_PCT}%): docker image prune -f; docker builder prune -f --filter until=168h; old backups"
}
c_containers() {
  local bad="" line name state health listing
  listing="$(docker ps -a --filter label=com.docker.compose.project=fixkaro-staging --format '{{.Names}} {{.State}} {{if .Status}}{{.Status}}{{end}}' 2>/dev/null)" \
    || { echo "fail containers: docker did not answer"; return; }
  [ -n "${listing}" ] || { echo "fail containers: none found for the fixkaro-staging project"; return; }
  while read -r name state health; do
    case "${name}" in *pg-certs*) continue;; esac
    [ "${state}" = running ] || bad="${bad} ${name}:${state}"
    [ "${health}" = unhealthy ] && bad="${bad} ${name}:unhealthy"
  done < <(printf '%s\n' "${listing}" \
           | awk '{ h="none"; if ($0 ~ /\(unhealthy\)/) h="unhealthy"; print $1, $2, h }')
  [ -z "${bad}" ] && echo "ok containers" || echo "fail containers not running/healthy:${bad}"
}
c_restarts() {  # an event: alerts when the total restart count went up since the last run
  local total prev ids counts
  ids="$(docker ps -aq --filter label=com.docker.compose.project=fixkaro-staging 2>/dev/null)" || { echo "fail restarts: docker did not answer"; return; }
  [ -n "${ids}" ] || { echo "fail restarts: no containers to count"; return; }
  # shellcheck disable=SC2086
  counts="$(docker inspect -f '{{.RestartCount}}' ${ids} 2>/dev/null)" || { echo "fail restarts: docker inspect failed"; return; }
  total="$(printf '%s\n' "${counts}" | awk '{s+=$1} END {print s+0}')"
  prev="$(cat "${STATE}/restarts" 2>/dev/null || echo "${total}")"
  echo "${total}" > "${STATE}/restarts.new"   # becomes the baseline only once an alert about it was delivered
  [ "${total}" -le "${prev}" ] && echo "ok restarts ${total}" || echo "fail containers restarted $(( total - prev )) time(s) since the last report"
}
c_cert() {  # checked hourly; the last result is reused in between
  local cache="${STATE}/cert"
  if [ -f "${cache}" ] && [ $(( $(date +%s) - $(stat -c %Y "${cache}") )) -lt 3600 ]; then cat "${cache}"; return; fi
  local end days
  end="$(echo | timeout 15 openssl s_client -connect 127.0.0.1:443 -servername "${API_HOST}" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)"
  if [ -z "${end}" ]; then echo "fail certificate for ${API_HOST} unreadable" | tee "${cache}"; return; fi
  days=$(( ( $(date -d "${end}" +%s) - $(date +%s) ) / 86400 ))
  { [ "${days}" -ge "${CERT_WARN_DAYS}" ] && echo "ok certificate ${days} days left" || echo "fail certificate for ${API_HOST} expires in ${days} days (Caddy renews at 30: read docker compose logs caddy)"; } | tee "${cache}"
}
c_backup() {
  [ -f "${STAGING}/backup.env" ] || { echo "fail backups not configured (no backup.env)"; return; }
  local newest age
  newest="$(ls -1t "${STAGING}"/backups/fixkaro-staging-*.dump.uploaded 2>/dev/null | head -1)"
  [ -n "${newest}" ] || { echo "fail no uploaded backup found"; return; }
  age=$(( ( $(date +%s) - $(stat -c %Y "${newest}") ) / 3600 ))
  [ "${age}" -lt "${BACKUP_MAX_AGE_HOURS}" ] && echo "ok backup ${age}h old" || echo "fail newest uploaded backup is ${age}h old (read backups/backup.log)"
}

CHECKS="health ready disk containers restarts cert backup"
if [ "${MODE}" = --status ]; then
  rc=0
  for c in ${CHECKS}; do line="$("c_${c}")"; printf '%-11s %s\n' "${c}" "${line}"; [ "${line%% *}" = ok ] || rc=1; done; exit "${rc}"
fi

# ---- state machine per check: alert after FAIL_AFTER fails, remind every REALERT_MINUTES, recovery once ----------
exec 9>"${STATE}/lock"; flock -n 9 || exit 0
NOW="$(date +%s)"
for c in ${CHECKS}; do
  result="$("c_${c}")"; status="${result%% *}"; msg="${result#* }"
  f="${STATE}/check_${c}"; fails=0; alerted=0; last=0
  [ -f "${f}" ] && read -r fails alerted last < "${f}"
  event=false; case "${c}:${msg}" in restarts:"containers restarted"*) event=true;; esac
  need="${FAIL_AFTER}"; [ "${event}" = true ] && need=1
  [ "${event}" = true ] && alerted=0   # every new restart is reported
  if [ "${status}" = ok ]; then
    if [ "${alerted}" = 1 ] && ! notify "RECOVERED ${c}: ${msg}"; then echo "0 1 ${last}" > "${f}"   # not delivered: try again
    else echo "0 0 0" > "${f}"; fi
    if [ "${c}" = restarts ] && [ -f "${STATE}/restarts.new" ]; then mv -f "${STATE}/restarts.new" "${STATE}/restarts"; fi
  else
    fails=$(( fails + 1 ))
    if [ "${fails}" -ge "${need}" ] && { [ "${alerted}" = 0 ] || [ $(( NOW - last )) -ge $(( REALERT_MINUTES * 60 )) ]; }; then
      prefix="FAILING"; [ "${alerted}" = 1 ] && prefix="STILL FAILING"
      # Marked as alerted only when delivered, so an unreachable channel is retried next minute
      if notify "${prefix} ${c}: ${msg}"; then
        alerted=1; last="${NOW}"
        [ "${event}" = true ] && mv -f "${STATE}/restarts.new" "${STATE}/restarts"
      fi
    fi
    [ "${event}" = true ] && alerted=0   # an event, not a state: no recovery message
    echo "${fails} ${alerted} ${last}" > "${f}"
  fi
done
exit 0
