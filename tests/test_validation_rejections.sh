#!/usr/bin/env bash
# Integration check against the project's source dataset; outputs stay in a temp directory.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
bash "$root/analyze.sh" "$root/incidents.csv" > /dev/null
python3 - <<'PY'
import csv

def load(path):
    with open(path, newline='') as f:
        return list(csv.DictReader(f))

excluded = {
    'cmvqe2pag003vmz01y0d6sii0',
    'cmrulq0fv008up301pat5u90d',
    'cmrlo7yka002kp30123m29bo6',
}
cleaned = load('cleaned.csv')
rejected = load('rejected.csv')
assert len(cleaned) == 5691
assert sum(r['recordType'] == 'INCIDENT' for r in cleaned) == 1900
assert not excluded.intersection(r['id'] for r in cleaned)
assert {r['id'] for r in rejected} == excluded
assert all('validation failure:' in r['reason'] for r in rejected)
issues = load('issues.csv')
errors = [r for r in issues if r['action'] == 'rejected validation error']
assert len(errors) == 7
assert {r['id'] for r in errors} == excluded
PY
cp cleaned.csv once.csv
bash "$root/analyze.sh" once.csv > /dev/null
cmp once.csv cleaned.csv
printf 'Passed: automatic validation exclusions, seven field diagnostics, incident count, and idempotence.\n'
