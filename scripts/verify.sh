#!/usr/bin/env bash
# Verification for this repo: the manifest parses, the SKILL.md version matches it,
# every referenced file exists, and the shell scripts parse.
set -euo pipefail
cd "$(dirname "$0")/.."

skill=skills/rust-lean-verification
fail=0
bad() { printf 'FAIL: %s\n' "$*" >&2; fail=1; }

jq -e . "$skill/metadata.json" > /dev/null || bad "metadata.json is not valid JSON"
ver=$(jq -r .version "$skill/metadata.json")
grep -q "^version: $ver\$" "$skill/SKILL.md" || bad "SKILL.md version != metadata.json $ver"

for ref in $(grep -o 'references/[a-z-]*\.md' "$skill/SKILL.md" | sort -u); do
  [ -f "$skill/$ref" ] || bad "SKILL.md references $ref which does not exist"
done

bash -n scripts/install-toolchain.sh || bad "install-toolchain.sh syntax"
bash -n scripts/verify.sh || bad "verify.sh syntax"

[ "$fail" -eq 0 ] && echo "all checks passed"
exit "$fail"
