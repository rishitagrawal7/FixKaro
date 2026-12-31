#!/usr/bin/env bash
# ONE command for every script and deploy test (fakes only; no network, docker, aws or secrets):
#   bash scripts/ci/run_script_tests.sh                 # everything (about 10 minutes on the Windows build PC)
#   bash scripts/ci/run_script_tests.sh backup deploy   # only these groups (from either test file)
#   FIXKARO_TEST_ROOT=/path/to/other/tree bash scripts/ci/run_script_tests.sh   # test another copy of the scripts
# Needs Windows with Git Bash, Windows PowerShell, node, git and keytool (the .ps1 scripts are tested for real).
# Exit 0 only when every test ran and passed; a missing tool or an empty group is a failure, never a pass.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TESTS="${HERE}/../tests"
FAILCLOSED="smoke image local env deploy monitor bootstrap gonogo pilotrelease hardening build ops evidence workflow cloud"
SCRIPTS="syntax bootstrap backup offsite migrate rollback lightsail secrets killswitch release install"

for tool in node git powershell cygpath keytool; do
  command -v "${tool}" >/dev/null || { echo "FAIL  ${tool} is not on PATH: the tests cannot run (this is not a pass)"; exit 2; }
done
a=""; b=""
if [ $# -eq 0 ]; then a="${FAILCLOSED}"; b="${SCRIPTS}"
else
  for g in "$@"; do
    known=false
    case " ${FAILCLOSED} " in *" ${g} "*) a="${a} ${g}"; known=true;; esac
    case " ${SCRIPTS} " in *" ${g} "*) b="${b} ${g}"; known=true;; esac
    ${known} || { echo "FAIL  unknown group: ${g}. Groups: ${FAILCLOSED} ${SCRIPTS}"; exit 2; }
  done
fi
echo "Testing the scripts in: ${FIXKARO_TEST_ROOT:-this checkout ($(cd "${HERE}/../.." && pwd))}"
out="$(mktemp)"; trap 'rm -f "${out}"' EXIT
rc=0
# shellcheck disable=SC2086
if [ -n "${a}" ]; then bash "${TESTS}/failclosed_tests.sh" ${a} 2>&1 | tee -a "${out}"; [ "${PIPESTATUS[0]}" -eq 0 ] || rc=1; fi
# shellcheck disable=SC2086
if [ -n "${b}" ]; then bash "${TESTS}/scripts_tests.sh" ${b} 2>&1 | tee -a "${out}"; [ "${PIPESTATUS[0]}" -eq 0 ] || rc=1; fi
passed="$(grep -c '^ok    ' "${out}")"; failed="$(grep -c '^NOT OK ' "${out}")"
echo
echo "ALL SCRIPT TESTS: ${passed} passed, ${failed} failed"
[ "${failed}" -eq 0 ] && [ "${passed}" -gt 0 ] && [ "${rc}" -eq 0 ] || { echo "RESULT: FAIL"; exit 1; }
echo "RESULT: PASS"
