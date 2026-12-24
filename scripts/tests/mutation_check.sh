#!/usr/bin/env bash
# Proves the tests can fail: breaks one guarded behaviour at a time (scripts/tests/mutants.json) in a COPY of the
# scripts in a temp folder, runs that behaviour's test group against the copy, and expects at least one failure.
# The repository is never modified.
#   bash scripts/tests/mutation_check.sh              # every mutant (30-60 minutes)
#   bash scripts/tests/mutation_check.sh deploy env   # only mutants of these groups
# A mutant counts as caught only when its named test fails. The groups must first pass on the unbroken copy.
# Exit 0 = every mutant was caught; 1 = one survived, could not be applied, or the unbroken copy was not green.
set -uo pipefail
TESTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "${TESTS}/../.." && pwd)"
W="$(mktemp -d)"; trap 'rm -rf "${W}"' EXIT
# Tracked files only: a real staging.env or backup.env in the checkout is never copied to %TEMP%.
# The two app files are read (not run) by preflight_release.ps1.
( cd "${SRC}" && git ls-files -z -- scripts deploy docs .gitleaks.toml lib/core/config/admin_feature_flags.dart lib/features/admin/presentation/admin_approval_engine_view.dart \
    backend/src/config/admin-module-flags.ts | tar --null -T - -cf - ) | tar -xf - -C "${W}" || exit 1

# id <TAB> group ; applying is done by node so that no shell quoting touches the code being replaced
node -e 'JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")).forEach((m,i)=>console.log([i,m[4]].join("\t")))' \
  "$(cygpath -w "${TESTS}/mutants.json")" | tr -d '\r' > "${W}/list"
cat > "${W}/apply.js" <<'EOF'
const fs = require('fs'), path = require('path');
const [, , table, index, src, dst] = process.argv;
const [name, file, find, replace] = JSON.parse(fs.readFileSync(table, 'utf8'))[+index];
const text = fs.readFileSync(path.join(src, file), 'utf8').replace(/\r\n/g, '\n');
console.log(name);
const every = JSON.parse(fs.readFileSync(table, 'utf8'))[+index][6] === 'all';
const hits = text.split(find).length - 1;
if (every ? hits < 1 : hits !== 1) process.exit(3);   // must match exactly once (or "all"), or the mutant proves nothing
fs.writeFileSync(path.join(dst, file), text.split(find).join(replace));
EOF

groups="$(cut -f2 "${W}/list" | sort -u | while read -r g; do [ $# -eq 0 ] || case " $* " in *" ${g} "*) ;; *) continue;; esac; echo "${g}"; done)"
[ -n "${groups}" ] || { echo "no mutant for: $*"; exit 1; }
# shellcheck disable=SC2086
if ! FIXKARO_TEST_ROOT="${W}" bash "${SRC}/scripts/ci/run_script_tests.sh" ${groups} < /dev/null > "${W}/base.log" 2>&1; then
  grep -E '^(NOT OK|FAIL|RESULT)' "${W}/base.log"
  echo "BASELINE FAILED: the unbroken copy is not green, so a failure would prove nothing"; exit 1
fi
echo "baseline: the unbroken copy passes ($(grep -c '^ok    ' "${W}/base.log") tests)"

total=0; caught=0; survived=0
while IFS=$'\t' read -r i group; do
  [ $# -eq 0 ] || case " $* " in *" ${group} "*) ;; *) continue;; esac
  total=$((total+1))
  file="$(node -e 'console.log(JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"))[+process.argv[2]][1])' "$(cygpath -w "${TESTS}/mutants.json")" "${i}" | tr -d '\r')"
  name="$(node "$(cygpath -w "${W}/apply.js")" "$(cygpath -w "${TESTS}/mutants.json")" "${i}" "$(cygpath -w "${SRC}")" "$(cygpath -w "${W}")" | tr -d '\r')"
  if [ "${PIPESTATUS[0]}" -ne 0 ]; then
    survived=$((survived+1)); echo "NOT APPLIED  ${name} (its text no longer matches ${file})"; continue
  fi
  FIXKARO_TEST_ROOT="${W}" bash "${SRC}/scripts/ci/run_script_tests.sh" "${group}" < /dev/null > "${W}/run.log" 2>&1; rc=$?
  cp "${SRC}/${file}" "${W}/${file}"   # undo
  fails="$(grep '^NOT OK ' "${W}/run.log" | sed 's/^NOT OK //' | head -4 | paste -sd '|' -)"
  expected="$(node -e 'console.log(JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"))[+process.argv[2]][5])' "$(cygpath -w "${TESTS}/mutants.json")" "${i}" | tr -d '\r')"
  if [ "${rc}" -ne 0 ] && grep '^NOT OK ' "${W}/run.log" | grep -qF -- "${expected}"; then caught=$((caught+1)); echo "CAUGHT    ${name}  ->  ${fails}"
  else survived=$((survived+1)); echo "SURVIVED  ${name}  (group ${group}, runner exit ${rc}, expected '${expected}' to fail; failed: ${fails:-nothing})"; fi
done < "${W}/list"

echo
echo "mutation check: ${caught} of ${total} breaks caught, ${survived} not"
[ "${survived}" -eq 0 ] && [ "${total}" -gt 0 ]
