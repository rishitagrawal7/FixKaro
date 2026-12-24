#!/usr/bin/env bash
# Proves the tests can fail: breaks one guarded behaviour at a time (scripts/tests/mutants.json) in a COPY of the
# scripts in a temp folder, runs that behaviour's test group against the copy, and expects at least one failure.
# The repository is never modified.
#   bash scripts/tests/mutation_check.sh              # every mutant (30-60 minutes)
#   bash scripts/tests/mutation_check.sh deploy env   # only mutants of these groups
# Exit 0 = every mutant was caught; 1 = one survived or could not be applied.
set -uo pipefail
TESTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "${TESTS}/../.." && pwd)"
W="$(mktemp -d)"; trap 'rm -rf "${W}"' EXIT
cp -r "${SRC}/scripts" "${SRC}/deploy" "${SRC}/docs" "${SRC}/.gitleaks.toml" "${W}/"

# id <TAB> group ; applying is done by node so that no shell quoting touches the code being replaced
node -e 'JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")).forEach((m,i)=>console.log([i,m[4]].join("\t")))' \
  "$(cygpath -w "${TESTS}/mutants.json")" | tr -d '\r' > "${W}/list"
cat > "${W}/apply.js" <<'EOF'
const fs = require('fs'), path = require('path');
const [, , table, index, src, dst] = process.argv;
const [name, file, find, replace] = JSON.parse(fs.readFileSync(table, 'utf8'))[+index];
const text = fs.readFileSync(path.join(src, file), 'utf8').replace(/\r\n/g, '\n');
console.log(name);
if (text.split(find).length !== 2) process.exit(3);   // must match exactly once, or the mutant proves nothing
fs.writeFileSync(path.join(dst, file), text.replace(find, () => replace));
EOF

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
  if [ "${rc}" -ne 0 ] && [ -n "${fails}" ]; then caught=$((caught+1)); echo "CAUGHT    ${name}  ->  ${fails}"
  else survived=$((survived+1)); echo "SURVIVED  ${name}  (group ${group}, runner exit ${rc})"; fi
done < "${W}/list"

echo
echo "mutation check: ${caught} of ${total} breaks caught, ${survived} not"
[ "${survived}" -eq 0 ] && [ "${total}" -gt 0 ]
