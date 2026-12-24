# Shared by scripts/tests/*_tests.sh (sourced). Fakes only: nothing here reaches a network, docker, aws or rclone.
# FIXKARO_TEST_ROOT: test the scripts of another tree (used by mutation_check.sh); fixtures stay from this one.
TESTS_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${FIXKARO_TEST_ROOT:-$(cd "${TESTS_HOME}/../.." && pwd)}"
FIX="${TESTS_HOME}/fixtures"
T="$(mktemp -d)"
PIDS=()
cleanup() { for p in "${PIDS[@]:-}"; do [ -n "${p}" ] && kill "${p}" 2>/dev/null; done; rm -rf "${T}"; }
trap cleanup EXIT
PASSED=0; FAILED=0
ok()  { PASSED=$((PASSED+1)); printf 'ok    %s\n' "$1"; }
bad() { FAILED=$((FAILED+1)); printf 'NOT OK %s\n' "$1"; sed 's/^/        | /' "${T}/out" 2>/dev/null | tail -15; }
# expect NAME RC [--has TEXT]... [--not TEXT]...   (checks the last run: $RC and ${T}/out)
expect() {
  local name="$1" rc="$2" good=true; shift 2
  [ "${RC}" = "${rc}" ] || good=false
  while [ $# -gt 0 ]; do
    case "$1" in
      --has) grep -qF -- "$2" "${T}/out" || good=false;;
      --not) grep -qF -- "$2" "${T}/out" && good=false;;
    esac
    shift 2
  done
  if ${good}; then ok "${name}"; else bad "${name} (exit ${RC})"; fi
}
# check NAME 'condition'  (for file-system outcomes)
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
run() { "$@" > "${T}/out" 2>&1; RC=$?; }
win() { cygpath -w "$1"; }
ps() { powershell -NoProfile -ExecutionPolicy Bypass -File "$@"; }
shim() { mkdir -p "$(dirname "$1")"; printf '#!/usr/bin/env bash\n%s\n' "$2" > "$1"; chmod +x "$1"; }
freeport() { node -e 'const s=require("net").createServer().listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close()})' | tr -d '\r'; }
serve() {  # serve SERVER ARGS... : a server that did not stay up is a failure, never a silent skip
  node "$@" > "${T}/server.log" 2>&1 & PIDS+=($!); sleep 1.5
  kill -0 "$!" 2>/dev/null || { cp "${T}/server.log" "${T}/out"; bad "fake server did not start: $1"; }
}
# fake_clock DIR : "sleep" returns at once and moves "date +%s" forward, so health-check deadlines pass in no time
fake_clock() {
  shim "$1/sleep" 'echo $(( $(cat "'"$1"'/slept" 2>/dev/null || echo 0) + ${1%.*} )) > "'"$1"'/slept"'
  shim "$1/date" 'if [ "$*" = +%s ]; then echo $(( $(/usr/bin/date +%s) + $(cat "'"$1"'/slept" 2>/dev/null || echo 0) )); else /usr/bin/date "$@"; fi'
}
want() { case " ${GROUPS_WANTED} " in *" $1 "*) return 0;; *) return 1;; esac; }
finish() {  # finish LABEL : non-zero when anything failed OR nothing ran (an empty run is not a pass)
  echo
  echo "$1: ${PASSED} passed, ${FAILED} failed"
  [ "${FAILED}" -eq 0 ] && [ "${PASSED}" -gt 0 ]
}
