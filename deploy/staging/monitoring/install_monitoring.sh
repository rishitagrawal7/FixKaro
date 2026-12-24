#!/usr/bin/env bash
# Installs (or updates) FixKaro staging monitoring. Run with sudo; safe to re-run.
#   sudo bash deploy/staging/monitoring/install_monitoring.sh [--staging-dir /home/ubuntu/fixkaro/deploy/staging] [--yes]
#
# - copies monitor.sh to /usr/local/lib/fixkaro-monitor/ (root-owned: the timer never runs a file the deploy user can edit)
# - /etc/fixkaro/alert.env (root, 600) from alert.env.example if missing; asks for the Telegram / email values
#   (hidden input; Enter skips). An existing file is never overwritten.
# - systemd: fixkaro-monitor.timer (every minute), fixkaro-alert-selftest.timer (Mondays 04:30 UTC = 10:00 IST)
# - logrotate for the monitor log and deploy/staging/backups/*.log; Docker container logs already rotate
#   (docker-compose.yml: json-file 20 MB x 5)
set -Eeuo pipefail
set +x
umask 077
[ "$(id -u)" -eq 0 ] || { echo "run with sudo"; exit 1; }

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAGING="$(cd "${HERE}/.." && pwd)"; ASSUME_YES=false
while [ $# -gt 0 ]; do
  case "$1" in
    --staging-dir) [ $# -ge 2 ] || { echo "--staging-dir needs a value"; exit 64; }; STAGING="$2"; shift 2;;
    --yes) ASSUME_YES=true; shift;;
    *) echo "unknown option: $1"; exit 64;;
  esac
done
[ -f "${STAGING}/docker-compose.yml" ] || { echo "not a deploy/staging folder: ${STAGING}"; exit 1; }
DEPLOY_USER="$(stat -c %U "${STAGING}")"

install -d -m 755 -o root -g root /usr/local/lib/fixkaro-monitor
install -m 755 -o root -g root "${HERE}/monitor.sh" /usr/local/lib/fixkaro-monitor/monitor.sh
install -d -m 700 -o root -g root /etc/fixkaro /var/lib/fixkaro-monitor
echo "OK    monitor.sh installed (root-owned copy)"

ALERT=/etc/fixkaro/alert.env
if [ ! -f "${ALERT}" ]; then
  install -m 600 -o root -g root "${HERE}/alert.env.example" "${ALERT}"
  if [ "${ASSUME_YES}" = false ] && [ -t 0 ]; then
    echo "Alert channel (Enter skips a value; edit later with: sudo nano ${ALERT})"
    setv() {  # setv KEY : hidden input written through the environment, never on a command line
      local v=""; read -r -s -p "  $1: " v; echo
      [ -n "${v}" ] || return 0
      K="$1" V="${v}" awk 'BEGIN{k=ENVIRON["K"];v=ENVIRON["V"]} index($0,k"=")==1{print k"="v;next}{print}' "${ALERT}" > "${ALERT}.tmp"
      chmod 600 "${ALERT}.tmp"; mv "${ALERT}.tmp" "${ALERT}"
    }
    for k in TELEGRAM_BOT_TOKEN TELEGRAM_CHAT_ID SMTP_URL SMTP_USER SMTP_PASSWORD ALERT_EMAIL_FROM ALERT_EMAIL_TO HEARTBEAT_URL; do setv "${k}"; done
  fi
  echo "OK    ${ALERT} created (root, 600)"
else
  chown root:root "${ALERT}"; chmod 600 "${ALERT}"
  echo "OK    ${ALERT} kept (root, 600)"
fi

cat > /etc/systemd/system/fixkaro-monitor.service <<EOF
[Unit]
Description=FixKaro staging monitor (health, ready, disk, containers, certificate, backups)
After=docker.service
[Service]
Type=oneshot
Environment=FIXKARO_STAGING=${STAGING}
ExecStart=/bin/bash /usr/local/lib/fixkaro-monitor/monitor.sh
EOF
cat > /etc/systemd/system/fixkaro-monitor.timer <<'EOF'
[Unit]
Description=Run the FixKaro monitor every minute
[Timer]
OnCalendar=*-*-* *:*:00
AccuracySec=10s
[Install]
WantedBy=timers.target
EOF
cat > /etc/systemd/system/fixkaro-alert-selftest.service <<EOF
[Unit]
Description=FixKaro weekly alert self-test
[Service]
Type=oneshot
Environment=FIXKARO_STAGING=${STAGING}
ExecStart=/bin/bash /usr/local/lib/fixkaro-monitor/monitor.sh --self-test
EOF
cat > /etc/systemd/system/fixkaro-alert-selftest.timer <<'EOF'
[Unit]
Description=FixKaro weekly alert self-test (Monday 10:00 IST)
[Timer]
OnCalendar=Mon *-*-* 04:30:00 UTC
Persistent=true
[Install]
WantedBy=timers.target
EOF
cat > /etc/systemd/system/fixkaro-digest.service <<EOF
[Unit]
Description=FixKaro daily digest to the founder
[Service]
Type=oneshot
Environment=FIXKARO_STAGING=${STAGING}
ExecStart=/bin/bash /usr/local/lib/fixkaro-monitor/monitor.sh --digest
EOF
cat > /etc/systemd/system/fixkaro-digest.timer <<'EOF'
[Unit]
Description=FixKaro daily digest (21:00 IST)
[Timer]
OnCalendar=*-*-* 15:30:00 UTC
Persistent=true
[Install]
WantedBy=timers.target
EOF
chmod 644 /etc/systemd/system/fixkaro-*.service /etc/systemd/system/fixkaro-*.timer
systemctl daemon-reload
systemctl enable --now fixkaro-monitor.timer fixkaro-alert-selftest.timer fixkaro-digest.timer >/dev/null 2>&1
echo "OK    timers enabled: fixkaro-monitor (1 min), fixkaro-alert-selftest (weekly), fixkaro-digest (daily 21:00 IST)"

cat > /etc/logrotate.d/fixkaro <<EOF
/var/log/fixkaro-monitor.log {
  weekly
  rotate 8
  compress
  missingok
  notifempty
  create 600 root root
}
${STAGING}/backups/*.log {
  weekly
  rotate 8
  compress
  missingok
  notifempty
  copytruncate
  su ${DEPLOY_USER} ${DEPLOY_USER}
}
EOF
chmod 644 /etc/logrotate.d/fixkaro
logrotate --debug /etc/logrotate.d/fixkaro >/dev/null 2>&1 && echo "OK    logrotate config valid" || echo "WARN  logrotate --debug reported a problem: logrotate -d /etc/logrotate.d/fixkaro"

if grep -qE '^(TELEGRAM_BOT_TOKEN|SMTP_URL)=.+' "${ALERT}"; then
  if FIXKARO_STAGING="${STAGING}" /bin/bash /usr/local/lib/fixkaro-monitor/monitor.sh --self-test; then
    echo "OK    test alert sent: check your phone / inbox"
  else echo "WARN  test alert failed: check ${ALERT} values (tail /var/log/fixkaro-monitor.log)"; fi
else
  echo "WARN  no alert channel configured yet: alerts only reach /var/log/fixkaro-monitor.log (sudo nano ${ALERT}, then re-run)"
fi
FIXKARO_STAGING="${STAGING}" /bin/bash /usr/local/lib/fixkaro-monitor/monitor.sh --status || true
