#!/usr/bin/env bash
# FixKaro staging: one-shot setup of a fresh Ubuntu (22.04/24.04) Lightsail instance in Mumbai. Safe to re-run.
#
# Copy it to the instance and run it as the normal login user (ubuntu), not root:
#   scp deploy/staging/bootstrap_server.sh ubuntu@<static-ip>:~
#   ssh ubuntu@<static-ip>
#   bash bootstrap_server.sh --domain example.in --email you@example.in
#
# Options:
#   --domain D          your domain without "staging." (sites: staging., staging-admin., staging-api.)   [asked if missing]
#   --email E           Let's Encrypt expiry email                                                       [asked if missing]
#   --repo URL          git URL to clone (default: https://github.com/rishitagrawal7/FixKaro.git)
#   --branch B          branch to deploy (default: main)
#   --dir PATH          checkout location (default: $HOME/fixkaro)
#   --update            git pull --ff-only an existing checkout before deploying
#   --yes               never prompt; stop instead wherever an answer is needed
#   --confirm-data-migration   with --yes: allow migrations on a database that already holds data (a verified
#                       backup is still taken first)
#   --skip-smoke        do not run scripts/staging/smoke.sh at the end
#   --mode staging|pilot   staging = testers only, OTP codes go to the in-box stub; pilot = real users: requires
#                       SMS_ADAPTER=msg91 with every MSG91 value and an explicit payment decision     [asked if missing]
#   --payment cash|test  pilot only: cash only, or Razorpay test mode (no real money; live keys never go here)
#   --dek-backed-up     with --yes: you already saved DATA_ENCRYPTION_KEY offline (otherwise asked, interactive)
#   --ufw               also enable ufw (22/80/443). Optional: the Lightsail firewall is the real boundary.
#
# Before the first run: GitHub > Actions > "Docker smoke (manual)" > Run workflow (on main) should be green; how to read
# it: docs/pilot-ops/TODAY_FOUNDER_CHECKLIST.md ("Docker smoke test"). Do not bootstrap from a commit whose run failed.
#
# What it does (each step is skipped when already done). Requirements: docs/pilot-ops/DEPLOY_REVIEW_2.md (end):
#   1. apt packages, Docker Engine + compose plugin, unattended security upgrades; checks you set the Lightsail firewall
#   2. clones the repo (prints a read-only deploy key to add on GitHub if the repo is private)
#   3. deploy/staging/staging.env from staging.env.example, chmod 600: generates POSTGRES_PASSWORD (hex), JWT_SECRET,
#      SMS_API_KEY and DATA_ENCRYPTION_KEY here on the server and never prints them. A value that is already set is
#      never replaced. Stops until you confirm an offline copy of DATA_ENCRYPTION_KEY. SMS / payment mode per --mode.
#   4. backup.env (chmod 600) must work first: up postgres/redis/sms-stub -> backup.sh (must upload) -> migrate.sh
#      (prisma migrate deploy, never migrate dev) -> migrate.sh --dry-run shows nothing pending. A database with data
#      needs an explicit confirmation (destructive Aadhaar-masking migration).
#   5. docker compose up --build (backend, Caddy with automatic HTTPS), waits for /health and /ready
#   6. daily backup cron, weekly restore test, monitoring timer (health, disk, restarts, cert, backups); restore test once
#   7. scripts/staging/smoke.sh --domain D once DNS points at this server; server-side go/no-go env checks
set -Eeuo pipefail
set +x   # never trace: secrets pass through variables below
umask 077

REPO_URL="https://github.com/rishitagrawal7/FixKaro.git"
BRANCH="main"
APP_DIR="${HOME}/fixkaro"
DOMAIN=""; EMAIL=""; UPDATE=false; ASSUME_YES=false; CONFIRM_DATA=false; SKIP_SMOKE=false
MODE=""; PAYMENT=""; DEK_BACKED_UP=false; USE_UFW=false

usage() { sed -n '2,40p' "$0"; exit 64; }
while [ $# -gt 0 ]; do
  case "$1" in
    --domain|--email|--repo|--branch|--dir|--mode|--payment) [ $# -ge 2 ] || { echo "$1 needs a value"; usage; };;&
    --domain) DOMAIN="$2"; shift 2;;
    --email) EMAIL="$2"; shift 2;;
    --repo) REPO_URL="$2"; shift 2;;
    --branch) BRANCH="$2"; shift 2;;
    --dir) APP_DIR="$2"; shift 2;;
    --update) UPDATE=true; shift;;
    --yes) ASSUME_YES=true; shift;;
    --confirm-data-migration) CONFIRM_DATA=true; shift;;
    --skip-smoke) SKIP_SMOKE=true; shift;;
    --mode) MODE="$2"; shift 2;;
    --payment) PAYMENT="$2"; shift 2;;
    --dek-backed-up) DEK_BACKED_UP=true; shift;;
    --ufw) USE_UFW=true; shift;;
    -h|--help) usage;;
    *) echo "unknown option: $1"; usage;;
  esac
done

# Repository files must stay world-readable (umask 022): the backend image is built from them and runs as uid 1001.
# Under this script's umask 077 a checkout would write 0600 files the container cannot read (LAUNCH_AUTOMATION_REVIEW LA-01).
git_pub() { ( umask 022; git "$@" ); }
say()  { printf '\n==== %s ====\n' "$*"; }
ok()   { printf 'OK    %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*"; }
die()  { printf 'FAIL  %s\n' "$*" >&2; exit 1; }
trap 'die "stopped at line ${LINENO} (command: ${BASH_COMMAND%% *}). Fix the cause and run the script again: finished steps are skipped."' ERR

interactive() { [ "${ASSUME_YES}" = false ] && [ -t 0 ]; }
ask() {  # ask VAR "question" : plain answer
  local __v="$1" __q="$2" __a=""
  interactive || die "need an answer for: ${__q} (run without --yes, or pass it as an option)"
  read -r -p "${__q}: " __a
  printf -v "${__v}" '%s' "${__a}"
}
ask_secret() {  # ask_secret VAR "question" : hidden answer, may be empty
  local __v="$1" __q="$2" __a=""
  interactive || { printf -v "${__v}" '%s' ""; return 0; }
  read -r -s -p "${__q}: " __a; echo
  printf -v "${__v}" '%s' "${__a}"
}

[ "$(id -u)" -ne 0 ] || die "run as the normal login user (ubuntu) with sudo rights, not as root"
command -v sudo >/dev/null || die "sudo is required"
[ -r /etc/os-release ] && . /etc/os-release
[ "${ID:-}" = "ubuntu" ] || die "this script supports Ubuntu only (found: ${ID:-unknown})"
sudo -v || die "sudo needs your password or rights"

if [ -z "${DOMAIN}" ]; then ask DOMAIN "Domain without 'staging.' (e.g. fixkaro.in)"; fi
DOMAIN="${DOMAIN,,}"; DOMAIN="${DOMAIN#https://}"; DOMAIN="${DOMAIN%/}"
[[ "${DOMAIN}" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]] || die "not a domain name: ${DOMAIN}"
[[ "${DOMAIN}" != *example.* ]] || die "use your real domain, not ${DOMAIN}"
if [ -z "${EMAIL}" ]; then ask EMAIL "Email for Let's Encrypt certificate notices"; fi
[[ "${EMAIL}" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || die "not a plain email address: ${EMAIL}"
STATE_DIR="${HOME}/.fixkaro-deploy"; mkdir -p "${STATE_DIR}"; chmod 700 "${STATE_DIR}"
[ -n "${MODE}" ] || MODE="$(cat "${STATE_DIR}/mode" 2>/dev/null || true)"
if [ -z "${MODE}" ]; then ask MODE "Is this 'staging' (testers only) or 'pilot' (real users)?"; fi
case "${MODE}" in staging|pilot) ;; *) die "--mode must be staging or pilot";; esac
[ -z "${PAYMENT}" ] || [[ "${PAYMENT}" =~ ^(cash|test)$ ]] || die "--payment must be cash or test"

# ---- 1. packages, Docker, firewall, automatic security updates ----------------------------------------------
say "1/7 System packages, Docker, firewall, security updates"
export DEBIAN_FRONTEND=noninteractive
sudo -E apt-get update -qq
sudo -E apt-get install -y -qq ca-certificates curl git gnupg openssl ufw unattended-upgrades cron dnsutils util-linux age >/dev/null
ok "base packages"

if ! sudo docker compose version >/dev/null 2>&1; then
  # Docker's own apt repository (docs.docker.com/engine/install/ubuntu)
  sudo install -m 0755 -d /etc/apt/keyrings
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  sudo chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
    | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
  sudo -E apt-get update -qq
  sudo -E apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin >/dev/null
fi
sudo systemctl enable --now docker >/dev/null 2>&1
id -nG "$(id -un)" | grep -qw docker || sudo usermod -aG docker "$(id -un)"
ok "docker $(sudo docker version --format '{{.Server.Version}}') with compose $(sudo docker compose version --short)"
# This shell may predate the docker group membership: run docker through sg until the next login
if docker info >/dev/null 2>&1; then DOCKER_RUN() { "$@"; }; else DOCKER_RUN() { sg docker -c "$(printf '%q ' "$@")"; }; fi

# The Lightsail firewall is the boundary (Docker's published ports bypass ufw): it cannot be read from inside the box
echo "Lightsail console > instance > Networking > IPv4 firewall must be exactly:"
echo "  SSH 22 restricted to YOUR IP,  HTTP 80 any,  HTTPS 443 any   (nothing else)"
echo "  IPv6 firewall too: the same, or IPv6 off. A port 22 rule for 'any IP' must not stay in either list."
if [ ! -f "${STATE_DIR}/firewall_confirmed" ]; then
  if interactive; then
    ask FW "Type FIREWALL-OK once the Lightsail firewall matches"
    [ "${FW}" = FIREWALL-OK ] || die "set the Lightsail firewall first, then run this again"
    date -u +%FT%TZ > "${STATE_DIR}/firewall_confirmed"
  else warn "firewall not confirmed (--yes): check it in the Lightsail console"; fi
fi
if [ "${USE_UFW}" = true ]; then
  sudo ufw default deny incoming >/dev/null
  sudo ufw default allow outgoing >/dev/null
  # The port sshd really listens on, so a changed one is not locked out
  SSH_PORT="$(sudo sshd -T 2>/dev/null | awk '$1=="port"{print $2; exit}' || true)"
  [[ "${SSH_PORT}" =~ ^[0-9]+$ ]] || SSH_PORT=22
  for p in "${SSH_PORT}/tcp" 80/tcp 443/tcp; do sudo ufw allow "$p" >/dev/null; done
  sudo ufw --force enable >/dev/null
  ok "ufw also on (22, 80, 443); it is a second layer only"
fi

# SSH: keys only, no root. Written only when this user already has a key, and removed again if sshd rejects it
if [ -s "${HOME}/.ssh/authorized_keys" ]; then
  printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\n' | sudo tee /etc/ssh/sshd_config.d/00-fixkaro.conf >/dev/null
  if sudo sshd -t; then
    sudo systemctl reload ssh >/dev/null 2>&1 || sudo systemctl reload sshd >/dev/null 2>&1 || warn "reload sshd yourself to apply the SSH settings"
    ok "ssh: key login only, no root login"
  else
    sudo rm -f /etc/ssh/sshd_config.d/00-fixkaro.conf; warn "sshd refused the hardening settings: removed, nothing changed"
  fi
else
  warn "no ~/.ssh/authorized_keys for $(id -un): password login left as it is (add a key, then re-run)"
fi

sudo tee /etc/apt/apt.conf.d/20auto-upgrades >/dev/null <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
sudo systemctl enable --now unattended-upgrades >/dev/null 2>&1
ok "unattended security upgrades on"

# ---- 2. repository -------------------------------------------------------------------------------------------
say "2/7 Repository"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "${SCRIPT_DIR}/docker-compose.yml" ] && [ -d "${SCRIPT_DIR}/../../.git" ]; then
  APP_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"; ok "using the checkout this script is in: ${APP_DIR}"
elif [ -d "${APP_DIR}/.git" ]; then
  ok "checkout exists: ${APP_DIR}"
else
  if ! GIT_TERMINAL_PROMPT=0 git ls-remote --exit-code "${REPO_URL}" "${BRANCH}" >/dev/null 2>&1; then
    # Private repository: a read-only deploy key for this server only
    KEY="${HOME}/.ssh/fixkaro_deploy"
    mkdir -p "${HOME}/.ssh"; chmod 700 "${HOME}/.ssh"
    [ -f "${KEY}" ] || ssh-keygen -q -t ed25519 -N "" -C "fixkaro-staging-deploy" -f "${KEY}"
    grep -q 'fixkaro_deploy' "${HOME}/.ssh/config" 2>/dev/null || printf 'Host github.com\n  IdentityFile %s\n  IdentitiesOnly yes\n' "${KEY}" >> "${HOME}/.ssh/config"
    chmod 600 "${HOME}/.ssh/config"
    # GitHub's published ed25519 fingerprint (docs.github.com "GitHub's SSH key fingerprints"); refuse anything else
    GH_FP="SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU"
    if ! ssh-keygen -F github.com -f "${HOME}/.ssh/known_hosts" >/dev/null 2>&1; then
      GH_KEY="$(ssh-keyscan -t ed25519 github.com 2>/dev/null | grep -v '^#' | head -1)"
      [ "$(printf '%s\n' "${GH_KEY}" | ssh-keygen -lf - 2>/dev/null | awk '{print $2}')" = "${GH_FP}" ] \
        || die "github.com answered with an unexpected host key: not trusting it (network interception?)"
      printf '%s\n' "${GH_KEY}" >> "${HOME}/.ssh/known_hosts"
    fi
    if [[ "${REPO_URL}" =~ ^https://github.com/(.+)$ ]]; then REPO_URL="git@github.com:${BASH_REMATCH[1]}"; fi
    if ! GIT_TERMINAL_PROMPT=0 git ls-remote --exit-code "${REPO_URL}" "${BRANCH}" >/dev/null 2>&1; then
      echo "The repository is private. Add this PUBLIC key on GitHub: repo > Settings > Deploy keys > Add (read-only):"
      cat "${KEY}.pub"
      die "then run this script again"
    fi
  fi
  git_pub clone --branch "${BRANCH}" "${REPO_URL}" "${APP_DIR}"
  ok "cloned ${BRANCH} into ${APP_DIR}"
fi
if [ "${UPDATE}" = true ]; then
  git -C "${APP_DIR}" diff --quiet || die "the checkout has local changes: not pulling"
  git_pub -C "${APP_DIR}" pull --ff-only
fi
ok "commit $(git -C "${APP_DIR}" rev-parse --short HEAD) ($(git -C "${APP_DIR}" rev-parse --abbrev-ref HEAD))"
STAGING="${APP_DIR}/deploy/staging"
cd "${STAGING}"
[ -f staging.env.example ] && [ -f migrate.sh ] && [ -f backup.sh ] || die "${STAGING} is missing the staging files"
COMPOSE=(docker compose --env-file staging.env)

# ---- 3. staging.env --------------------------------------------------------------------------------------------
say "3/7 staging.env (secrets generated here, never printed)"
# get_env KEY -> current value (no output when absent). set_env KEY : value read from the variable NEWVAL, passed to
# awk through the environment so it never appears on a command line or in the process list.
get_env() { awk -v k="$1" 'index($0, k"=")==1 { print substr($0, length(k)+2); exit }' staging.env; }
is_placeholder() { case "$1" in ""|*CHANGE_ME*) return 0;; *) return 1;; esac; }
set_env() {
  local key="$1" tmp
  # An unchanged value leaves the file (and its time) alone: server_env_check.sh compares that time with the container
  if grep -q "^${key}=" staging.env && [ "$(get_env "${key}")" = "${NEWVAL}" ]; then return 0; fi
  tmp="$(mktemp staging.env.XXXXXX)"
  K="${key}" NEWVAL="${NEWVAL}" awk 'BEGIN { k=ENVIRON["K"]; v=ENVIRON["NEWVAL"]; done=0 }
    index($0, k"=")==1 { if (!done) { print k"="v; done=1 }; next }
    { print }
    END { if (!done) print k"="v }' staging.env > "${tmp}"
  chmod 600 "${tmp}"; mv "${tmp}" staging.env
}
fill_if_placeholder() {  # fill_if_placeholder KEY : only when the current value is empty or CHANGE_ME
  local key="$1"
  if is_placeholder "$(get_env "${key}")"; then set_env "${key}"; ok "${key} set"; else ok "${key} already set: kept"; fi
}

if [ ! -f staging.env ]; then
  # A database volume from an earlier install would not accept a newly generated password
  if DOCKER_RUN docker volume inspect fixkaro-staging_postgres_data >/dev/null 2>&1; then
    die "a Postgres volume (fixkaro-staging_postgres_data) exists but staging.env does not: restore the old staging.env from your backup instead of generating new secrets"
  fi
  cp staging.env.example staging.env
  ok "staging.env created from staging.env.example"
fi
[ "$(stat -c %a staging.env)" = 600 ] || chmod 600 staging.env

OLD_DOMAIN="$(get_env STAGING_DOMAIN)"
NEWVAL="${DOMAIN}"; set_env STAGING_DOMAIN
NEWVAL="${EMAIL}"; set_env ACME_EMAIL
if is_placeholder "$(get_env CORS_ORIGINS)" || [ "$(get_env CORS_ORIGINS)" = "https://staging.${OLD_DOMAIN},https://staging-admin.${OLD_DOMAIN}" ]; then NEWVAL="https://staging.${DOMAIN},https://staging-admin.${DOMAIN}"; set_env CORS_ORIGINS; fi
NEWVAL="production"; set_env NODE_ENV
NEWVAL="1"; set_env TRUST_PROXY
ok "STAGING_DOMAIN, ACME_EMAIL, CORS_ORIGINS, NODE_ENV=production, TRUST_PROXY=1"
case "$(get_env CORS_ORIGINS)" in *"${DOMAIN}"*) ;; *) warn "CORS_ORIGINS in staging.env does not mention ${DOMAIN}: check it";; esac

if is_placeholder "$(get_env POSTGRES_PASSWORD)" && DOCKER_RUN docker volume inspect fixkaro-staging_postgres_data >/dev/null 2>&1; then
  die "POSTGRES_PASSWORD is empty but a database volume already exists: put the old password back in staging.env"
fi
if is_placeholder "$(get_env DATA_ENCRYPTION_KEY)" && DOCKER_RUN docker volume inspect fixkaro-staging_postgres_data >/dev/null 2>&1; then
  die "DATA_ENCRYPTION_KEY is empty but a database volume already exists: put the original key back in staging.env (a new key cannot read stored bank numbers)"
fi
NEWVAL="$(openssl rand -hex 24)"; fill_if_placeholder POSTGRES_PASSWORD
NEWVAL="$(openssl rand -hex 32)"; fill_if_placeholder JWT_SECRET
NEWVAL="$(openssl rand -hex 16)"; fill_if_placeholder SMS_API_KEY
NEWVAL="$(openssl rand -base64 32)"; fill_if_placeholder DATA_ENCRYPTION_KEY
NEWVAL="$(openssl rand -hex 16)"; fill_if_placeholder SMS_STUB_API_KEY
NEWVAL=""

# Razorpay TEST keys come from the founder's dashboard: asked once, hidden, optional
for k in RAZORPAY_KEY_ID RAZORPAY_KEY_SECRET RAZORPAY_WEBHOOK_SECRET; do
  if is_placeholder "$(get_env "${k}")"; then
    ask_secret NEWVAL "Razorpay TEST ${k} (Enter to skip; payments stay off until set)"
    if [ -z "${NEWVAL}" ]; then warn "${k} not set: online payment will fail on staging until you fill it in staging.env"
    elif [ "${k}" = RAZORPAY_KEY_ID ] && [[ ! "${NEWVAL}" =~ ^rzp_test_[A-Za-z0-9]+$ ]]; then warn "${k} must be a TEST key id (rzp_test_...): not written"
    elif [[ "${NEWVAL}" == rzp_live_* ]]; then warn "live Razorpay keys never go on staging: not written"
    else set_env "${k}"; ok "${k} set"; fi
    NEWVAL=""
  else ok "${k} already set: kept"; fi
done
grep -qE '^[[:space:]]*(export[[:space:]]+)?YOUPI_' staging.env && die "staging.env contains YOUPI_* settings: staging takes no UPI money, remove them"
grep -qiE '^[[:space:]]*(export[[:space:]]+)?AUTO_MIGRATE_ON_BOOT=["'"'"']?true' staging.env && die "AUTO_MIGRATE_ON_BOOT=true in staging.env: remove it (migrations run only through migrate.sh after a backup)"
grep -qiE '^[[:space:]]*(export[[:space:]]+)?DEV_SKIP_OTP=["'"'"']?true' staging.env && die "DEV_SKIP_OTP=true in staging.env: remove it"
grep -qiE '^[[:space:]]*(export[[:space:]]+)?TRUST_PROXY=["'"'"']?true' staging.env && die "TRUST_PROXY=true in staging.env: use 1"

# SMS: staging = stand-in gateway; pilot = MSG91 with every value (DEPLOY_REVIEW_2 D-01)
MSG91_KEYS="SMS_TEMPLATE_ID SMS_SENDER_ID SMS_DLT_ENTITY_ID SMS_DLT_TEMPLATE_ID"
if [ "${MODE}" = staging ]; then
  if [ -z "$(get_env SMS_ADAPTER)" ]; then NEWVAL=gateway; set_env SMS_ADAPTER; fi
  # The backend posts OTPs to the stub with SMS_API_KEY, so both must hold the same throwaway key
  # (not when staging.env is set for MSG91: a pilot box re-run as staging must not hand the stub the real key)
  if [ "$(get_env SMS_ADAPTER)" = gateway ]; then NEWVAL="$(get_env SMS_API_KEY)"; set_env SMS_STUB_API_KEY; NEWVAL=""; fi
  [ "$(get_env SMS_ADAPTER)" = gateway ] && ok "SMS: stand-in gateway (testers read codes on the server; no real SMS)" \
    || ok "SMS: $(get_env SMS_ADAPTER)"
else
  if [ "$(get_env SMS_ADAPTER)" != msg91 ]; then
    echo "Pilot mode needs real OTP SMS through MSG91 (docs/SMS_SETUP.md: DLT entity, sender ID, template)."
    ask_secret NEWVAL "MSG91 authkey (hidden; replaces the stand-in SMS key)"
    [ -n "${NEWVAL}" ] || die "pilot mode needs the MSG91 authkey: nothing changed in SMS settings"
    MSG91_AUTH="${NEWVAL}"; NEWVAL=""
    for k in ${MSG91_KEYS}; do
      if is_placeholder "$(get_env "${k}")"; then ask NEWVAL "${k}"; [ -n "${NEWVAL}" ] || die "${k} is required for MSG91"; set_env "${k}"; fi
    done
    NEWVAL="${MSG91_AUTH}"; set_env SMS_API_KEY; MSG91_AUTH=""; NEWVAL=""
    NEWVAL=msg91; set_env SMS_ADAPTER
  fi
  if [ "$(get_env SMS_STUB_API_KEY)" = "$(get_env SMS_API_KEY)" ]; then
    NEWVAL="$(openssl rand -hex 16)"; set_env SMS_STUB_API_KEY; NEWVAL=""
  fi
  for k in SMS_API_KEY ${MSG91_KEYS}; do is_placeholder "$(get_env "${k}")" && die "pilot mode: ${k} is empty in staging.env"; done
  ok "SMS: MSG91 (all five values present; values not shown)"
  # Payment decision, recorded once (live Razorpay keys never go on this stack)
  [ -n "${PAYMENT}" ] || PAYMENT="$(cat "${STATE_DIR}/payment_mode" 2>/dev/null || true)"
  if [ -z "${PAYMENT}" ]; then
    echo "Payments for the pilot: 'cash' = cash only (turn online payment off: scripts/ops/kill_switch.ps1 -Action stop-payments),"
    echo "  'test' = Razorpay TEST mode: the app shows online payment but NO real money moves."
    ask PAYMENT "Type cash or test"
  fi
  [[ "${PAYMENT}" =~ ^(cash|test)$ ]] || die "payment decision must be cash or test"
  echo "${PAYMENT}" > "${STATE_DIR}/payment_mode"
  ok "pilot payment decision: ${PAYMENT} (recorded in ${STATE_DIR}/payment_mode)"
fi
echo "${MODE}" > "${STATE_DIR}/mode"
[ "$(stat -c %a staging.env)" = 600 ] || chmod 600 staging.env
ok "staging.env is mode $(stat -c %a staging.env), owner $(stat -c %U staging.env)"

# DATA_ENCRYPTION_KEY offline copy: confirmed once per key (D-08). Only a short fingerprint is stored, never the key.
DEK_FP="$(get_env DATA_ENCRYPTION_KEY | sha256sum | cut -c1-12)"
if [ "$(cat "${STATE_DIR}/dek_confirmed" 2>/dev/null)" != "${DEK_FP}" ]; then
  echo "BACK UP DATA_ENCRYPTION_KEY NOW: it is the DATA_ENCRYPTION_KEY line of ${STAGING}/staging.env on this server."
  echo "  In a private terminal: grep ^DATA_ENCRYPTION_KEY= ${STAGING}/staging.env ; then run: clear (scrollback)"
  echo "  Put it in your password manager plus 2 offline copies (docs/DATA_ENCRYPTION.md), NOT next to the backups."
  echo "  Without it, stored bank numbers can never be read again."
  if [ "${ASSUME_YES}" = true ]; then
    [ "${DEK_BACKED_UP}" = true ] || die "confirm the offline copy: re-run with --dek-backed-up (or without --yes)"
  else
    ask DEKOK "Type SAVED once the key is stored offline"
    [ "${DEKOK}" = SAVED ] || die "not confirmed: the backend is not started until the key is saved"
  fi
  echo "${DEK_FP}" > "${STATE_DIR}/dek_confirmed"
fi
ok "DATA_ENCRYPTION_KEY offline copy confirmed"

# Folders the containers mount must exist, owned by this user, before compose would create them as root
mkdir -p backups web/customer web/admin
chmod 750 backups

# backup.env must work before the database is touched (DEPLOY_REVIEW_2 requirement 6)
if [ ! -f backup.env ]; then
  interactive || die "backup.env missing: cp backup.env.example backup.env, fill it (chmod 600), re-run"
  echo "Backups go to a bucket (Lightsail > Storage > Create bucket in Mumbai, then an access key for that bucket)."
  ask BUCKET "Bucket name"
  ask_secret AKID "Bucket access key ID (hidden)"
  ask_secret ASK "Bucket secret access key (hidden)"
  [ -n "${BUCKET}" ] && [ -n "${AKID}" ] && [ -n "${ASK}" ] || die "bucket name and both keys are needed"
  [[ "${BUCKET}" =~ ^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$ ]] || die "not a valid bucket name (lowercase letters, digits, dots, dashes)"
  [[ "${AKID}" =~ ^[A-Z0-9]{16,128}$ ]] || die "the access key ID does not look like one (16+ capital letters/digits)"
  [[ "${ASK}" =~ ^[A-Za-z0-9/+=]{20,128}$ ]] || die "the secret key has unexpected characters"
  ( umask 077; sed -e "s|^BACKUP_BUCKET=.*|BACKUP_BUCKET=${BUCKET}|" backup.env.example \
      | K1="${AKID}" K2="${ASK}" awk '/^AWS_ACCESS_KEY_ID=/{print "AWS_ACCESS_KEY_ID=" ENVIRON["K1"]; next}
                                       /^AWS_SECRET_ACCESS_KEY=/{print "AWS_SECRET_ACCESS_KEY=" ENVIRON["K2"]; next} {print}' > backup.env )
  AKID=""; ASK=""
  ok "backup.env written (mode 600)"
fi
chmod 600 backup.env
grep -q 'CHANGE_ME' backup.env && die "backup.env still has CHANGE_ME values: fill them, re-run"

# ---- 4. database and migrations -------------------------------------------------------------------------------
say "4/7 Database and migrations (prisma migrate deploy only)"
DOCKER_RUN "${COMPOSE[@]}" up -d postgres redis sms-stub
for i in $(seq 1 60); do
  [ "$(DOCKER_RUN docker inspect -f '{{.State.Health.Status}}' "$(DOCKER_RUN "${COMPOSE[@]}" ps -q postgres)" 2>/dev/null)" = healthy ] && break
  [ "${i}" -lt 60 ] || die "Postgres did not become healthy: ${COMPOSE[*]} logs postgres"
  sleep 3
done
ok "Postgres healthy"
# The app's own role (data access only) and the migration role; generates their passwords in staging.env once
DOCKER_RUN bash ./db_roles.sh || die "database roles could not be set up"
PSQL=("${COMPOSE[@]}" exec -T postgres psql -U fixkaro -d fixkaro -v ON_ERROR_STOP=1 -At)
HAS_USERS="$(DOCKER_RUN "${PSQL[@]}" -c "SELECT to_regclass('public.users') IS NOT NULL")"
ROWS=0
if [ "${HAS_USERS}" = t ]; then ROWS="$(DOCKER_RUN "${PSQL[@]}" -c "SELECT (SELECT count(*) FROM users) + (SELECT count(*) FROM bookings)")"; fi
HAS_MIGRATIONS="$(DOCKER_RUN "${PSQL[@]}" -c "SELECT to_regclass('public._prisma_migrations') IS NOT NULL")"
AADHAAR_DONE=f
if [ "${HAS_MIGRATIONS}" = t ]; then
  AADHAAR_DONE="$(DOCKER_RUN "${PSQL[@]}" -c "SELECT EXISTS (SELECT 1 FROM _prisma_migrations WHERE migration_name LIKE '%mask_aadhaar_numbers' AND finished_at IS NOT NULL)")"
fi

# Pending = migration folders in the checkout that are not recorded as finished in the database
APPLIED=""
if [ "${HAS_MIGRATIONS}" = t ]; then APPLIED="$(DOCKER_RUN "${PSQL[@]}" -c "SELECT migration_name FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL")"; fi
PENDING=0
for d in "${APP_DIR}"/backend/prisma/migrations/*/; do
  name="$(basename "${d}")"
  printf '%s\n' "${APPLIED}" | grep -qxF "${name}" || PENDING=$((PENDING+1))
done
ok "${PENDING} migration(s) pending"

if [ "${PENDING}" -gt 0 ] && [ "${ROWS}" -gt 0 ]; then
  warn "this database already holds data (${ROWS} users + bookings)."
  if [ "${AADHAAR_DONE}" != t ]; then
    echo "  DATA-DESTRUCTIVE: migration 20261219100000_mask_aadhaar_numbers keeps only the last 4 digits of every"
    echo "  Aadhaar number in worker_kyc_documents. The full numbers cannot be recovered afterwards except from a backup."
  fi
  if [ "${ASSUME_YES}" = true ]; then
    [ "${CONFIRM_DATA}" = true ] || die "database has data: re-run with --confirm-data-migration to migrate it (a backup is taken first)"
  else
    ask ANSWER "Type MIGRATE ${DOMAIN} to take a backup and apply pending migrations to this data"
    [ "${ANSWER}" = "MIGRATE ${DOMAIN}" ] || die "not confirmed: nothing was migrated"
  fi
fi
# backup.sh: verified dump, uploaded off the box (it must succeed before any migration)
DOCKER_RUN bash ./backup.sh >> backups/backup.log 2>&1 || die "backup.sh failed (read ${STAGING}/backups/backup.log): fix the bucket/key, then re-run"
DUMP="$(ls -1t backups/fixkaro-staging-*.dump | head -1)"
[ -f "${DUMP}.uploaded" ] || die "the newest backup was not uploaded: read backups/backup.log"
ok "backup uploaded: ${DUMP}"
if [ "${PENDING}" -gt 0 ]; then
  DOCKER_RUN "${COMPOSE[@]}" build backend
  DOCKER_RUN bash ./migrate.sh --yes-destructive   # data in the database was confirmed above
  ok "migrations applied"
fi
DOCKER_RUN bash ./migrate.sh --dry-run > "${STATE_DIR}/migrate-dry-run.txt" 2>&1 || die "migrate.sh --dry-run failed: read ${STATE_DIR}/migrate-dry-run.txt"
grep -qi 'not yet been applied' "${STATE_DIR}/migrate-dry-run.txt" && die "migrations still pending after migrate.sh: read ${STATE_DIR}/migrate-dry-run.txt"
ok "no migration pending"

# ---- 5. full stack ---------------------------------------------------------------------------------------------
say "5/7 Backend + Caddy (HTTPS)"
DOCKER_RUN "${COMPOSE[@]}" up -d --build
for i in $(seq 1 80); do
  [ "$(DOCKER_RUN docker inspect -f '{{.State.Health.Status}}' "$(DOCKER_RUN "${COMPOSE[@]}" ps -q backend)" 2>/dev/null)" = healthy ] && break
  [ "${i}" -lt 80 ] || die "backend did not become healthy: ${COMPOSE[*]} logs --tail 100 backend"
  sleep 3
done
DOCKER_RUN "${COMPOSE[@]}" exec -T backend wget -q -O - http://localhost:3000/health | grep -q '"status":"ok"' || die "/health is not ok"
DOCKER_RUN "${COMPOSE[@]}" exec -T backend wget -q -O - http://localhost:3000/ready | grep -q '"database":"connected"' || die "/ready does not report the database connected"
ok "backend healthy: /health ok, /ready database connected"
# For server_env_check.sh --proof: this commit is what the running image was just built from (not if files were edited)
if [ -n "$(git -C "${APP_DIR}" status --porcelain --untracked-files=no)" ]; then
  rm -f "${STATE_DIR}/running.env"; warn "tracked files are edited: what runs is not a commit, so the live check will say not proven"
else
  printf 'COMMIT=%s\nIMAGE=%s\n' "$(git -C "${APP_DIR}" rev-parse HEAD)" \
    "$(DOCKER_RUN docker inspect -f '{{.Image}}' "$(DOCKER_RUN "${COMPOSE[@]}" ps -q backend)")" > "${STATE_DIR}/running.env"
fi # running record
[ -f web/customer/index.html ] || warn "web/customer is empty: build it on the laptop (scripts\\release\\build_all.ps1) and upload as in docs/STAGING_RUNBOOK.md"
[ -f web/admin/index.html ] || warn "web/admin is empty: same as above"

# ---- 6. backups -----------------------------------------------------------------------------------------------
say "6/7 Backup cron, restore test, monitoring"
RESTORE_RESULT=skipped; MONITORING=ok
{
  CRON_BACKUP="30 21 * * * cd ${STAGING} && bash ./backup.sh >> backups/backup.log 2>&1 # fixkaro-backup"
  CRON_RESTORE="30 22 * * 0 cd ${STAGING} && bash ./restore-test.sh >> backups/restore-test.log 2>&1 # fixkaro-restore-test"
  { crontab -l 2>/dev/null | grep -v -e '# fixkaro-backup$' -e '# fixkaro-restore-test$' || true
    echo "${CRON_BACKUP}"; echo "${CRON_RESTORE}"; } | crontab -
  ok "cron: backup daily 21:30 UTC (03:00 IST), restore test Sundays 22:30 UTC"
  if DOCKER_RUN bash ./restore-test.sh >> backups/restore-test.log 2>&1; then RESTORE_RESULT=passed; ok "restore test passed (backups/restore-test.log)"
  else RESTORE_RESULT=FAILED; warn "restore test FAILED: read backups/restore-test.log"; fi
}
# Monitoring (health, disk >= 80 %, restarts, certificate, backup age) as a root systemd timer; alert token root-only
if sudo bash "${STAGING}/monitoring/install_monitoring.sh" --staging-dir "${STAGING}" $( [ "${ASSUME_YES}" = true ] && echo --yes ); then
  ok "monitoring installed (systemctl list-timers 'fixkaro-*')"
else MONITORING=FAILED; warn "monitoring install failed: sudo bash ${STAGING}/monitoring/install_monitoring.sh"; fi

# ---- 7. smoke --------------------------------------------------------------------------------------------------
say "7/7 Smoke test"
SMOKE="${APP_DIR}/scripts/staging/smoke.sh"
PUBLIC_IP="$(curl -fsS --max-time 10 https://checkip.amazonaws.com 2>/dev/null | tr -d '[:space:]' || true)"
DNS_OK=true
for h in "staging-api.${DOMAIN}" "staging.${DOMAIN}" "staging-admin.${DOMAIN}"; do
  got="$(dig +short A "${h}" | tail -1)"
  if [ -n "${PUBLIC_IP}" ] && [ "${got}" = "${PUBLIC_IP}" ]; then ok "DNS ${h} -> ${got}"; else warn "DNS ${h} -> '${got:-nothing}', this server is '${PUBLIC_IP:-unknown}'"; DNS_OK=false; fi
done
SMOKE_RC=skipped
if [ "${SKIP_SMOKE}" = true ]; then warn "smoke skipped (--skip-smoke)"
elif [ "${DNS_OK}" = false ]; then warn "DNS does not point here yet: add the A records, wait, then run: bash ${SMOKE} --domain ${DOMAIN}"
else
  sleep 20   # first certificate issue
  # "|| SMOKE_RC=$?": with an ERR trap, set +e alone would still stop the script on a failing smoke
  SMOKE_RC=0; bash "${SMOKE}" --domain "${DOMAIN}" || SMOKE_RC=$?
fi

say "Go/no-go checks on this server (staging.env never leaves the box)"
GN_FAIL=0
gn() { if eval "$2"; then ok "$1"; else warn "NO-GO: $1"; GN_FAIL=$((GN_FAIL+1)); fi; }
gn "TRUST_PROXY is 1" '[ "$(get_env TRUST_PROXY)" = 1 ]'
gn "NODE_ENV is production" '[ "$(get_env NODE_ENV)" = production ]'
gn "DATA_ENCRYPTION_KEY is 32 bytes" '[ "$(get_env DATA_ENCRYPTION_KEY | base64 -d 2>/dev/null | wc -c)" -eq 32 ]'
gn "JWT_SECRET is at least 32 characters" '[ "$(get_env JWT_SECRET | tr -d "\n" | wc -c)" -ge 32 ]'
gn "no DEV_SKIP_OTP / AUTO_MIGRATE_ON_BOOT / YOUPI_*" '! grep -qiE "^(DEV_SKIP_OTP=.?true|AUTO_MIGRATE_ON_BOOT=.?true|YOUPI_)" staging.env'
gn "staging.env and backup.env are mode 600" '[ "$(stat -c %a staging.env)" = 600 ] && [ "$(stat -c %a backup.env)" = 600 ]'
gn "no live Razorpay key" '! grep -q "rzp_live_" staging.env'
[ "${MODE}" = pilot ] && gn "pilot: SMS_ADAPTER=msg91" '[ "$(get_env SMS_ADAPTER)" = msg91 ]'
gn "restore test passed" '[ "${RESTORE_RESULT}" = passed ]'
gn "monitoring installed" '[ "${MONITORING}" = ok ]'
gn "Lightsail firewall confirmed" '[ -f "${STATE_DIR}/firewall_confirmed" ]'
echo "Laptop next step (checks this server again over SSH; docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md T-1):"
echo "  powershell -ExecutionPolicy Bypass -File scripts\\release\\go_nogo.ps1 -ApiBaseUrl https://staging-api.${DOMAIN} -WebUrl https://staging.${DOMAIN} -AdminUrl https://staging-admin.${DOMAIN} -ServerEnvChecked -ServerSshKey <your-ssh-key> -ExpectMode ${MODE} -ServerRestoreTested <date>"

say "Summary"
echo "Checkout:   ${APP_DIR} @ $(git -C "${APP_DIR}" rev-parse --short HEAD)"
echo "API:        https://staging-api.${DOMAIN}   (customer web: https://staging.${DOMAIN}, admin: https://staging-admin.${DOMAIN})"
echo "Secrets:    ${STAGING}/staging.env (mode 600). Back up DATA_ENCRYPTION_KEY from it; values were not printed."
echo "Mode:       ${MODE}$( [ "${MODE}" = pilot ] && echo ", payments: ${PAYMENT}")"
echo "Backups:    ${STAGING}/backups (latest uploaded: ${DUMP}); restore test: ${RESTORE_RESULT}"
echo "Smoke:      ${SMOKE_RC} (0 = all passed)"
echo "Re-run this script any time: finished steps are skipped and set secrets are kept."
[ "${GN_FAIL}" -eq 0 ] || { echo "GO/NO-GO: ${GN_FAIL} check(s) failed (see NO-GO lines)"; exit 1; }
case "${SMOKE_RC}" in
  0) echo "GO/NO-GO: all server checks and the smoke test passed."; exit 0;;
  skipped) echo "GO/NO-GO: NOT COMPLETE - the smoke test was SKIPPED. Do not go live on this result: run scripts/staging/smoke.sh --domain ${DOMAIN}"; exit 2;;
  *) echo "GO/NO-GO: NO - the smoke test did not pass (exit ${SMOKE_RC})."; exit 1;;
esac
