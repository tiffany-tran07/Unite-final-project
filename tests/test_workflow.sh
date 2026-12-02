#!/usr/bin/env bash
# Requires chart dependencies and Chrome, like run.sh. Never overwrites project outputs.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
project="$tmp/project"
mkdir -p "$project" "$tmp/outside"
cp "$root/run.sh" "$root/analyze.sh" "$project/"
for dir in ai_evolution ai_category_analysis societal_impact; do
    mkdir -p "$project/$dir"
    cp "$root/$dir/"*.sh "$project/$dir/"
done
cp "$root/ai_evolution/"*.py "$project/ai_evolution/"
cd "$tmp/outside"
expect_failure() {
    if bash "$project/run.sh" > "$tmp/console.txt" 2>&1; then
        echo "FAIL: expected failure: $1" >&2; exit 1
    fi
    grep -q "$2" "$project/logs/run.log"
    echo "Passed: $1 (nonzero exit and logged error)."
}
expect_failure 'missing input' 'ERROR: incidents.csv is missing'
printf 'incorrect,header\n' > "$project/incidents.csv"
expect_failure 'malformed CSV header' 'Expected the original 23-column schema'
python3 - "$project/incidents.csv" <<'PY'
import csv, sys
header = 'id,title,summary,dateOccurred,datePublished,dateIngested,sourceUrl,sourceName,category,severity,developers,deployers,harmedParties,location,sector,tags,imageUrl,categoryConfidence,severityConfidence,classifierModel,classifierReason,sourceLicense,recordType'.split(',')
with open(sys.argv[1], 'w', newline='') as f:
    writer = csv.DictWriter(f, fieldnames=header, quoting=csv.QUOTE_ALL)
    writer.writeheader()
    # Missing years also exercise safe handling of empty time groups.
    for i, year in enumerate((2022, 2025, 2026)):
        writer.writerow(dict(id=f'cm{i:023d}', title='Synthetic incident',
            summary='A sufficiently detailed synthetic incident summary.',
            dateOccurred=f'{year}-01-01T00:00:00.000Z',
            sourceUrl='https://example.com', sourceName='Test source',
            category='LLM', severity='HIGH' if year == 2025 else 'MEDIUM',
            harmedParties='General public', sourceLicense='Apache-2.0', recordType='INCIDENT'))
PY
python3 -m venv --without-pip "$project/.venv"
expect_failure 'missing Python dependencies' 'ERROR: Install Python dependencies'
rm -rf "$project/.venv"
bash "$project/run.sh" > "$tmp/console.txt" 2>&1 || { tail -40 "$tmp/console.txt"; exit 1; }
grep -q 'Workflow completed:' "$project/logs/run.log"
for chart in 01_incidents_per_year 02_yoy_change 03_severity_mix 04_high_critical_share; do
    test -s "$project/ai_evolution/$chart.png"
done
test -s "$project/ai_category_analysis/tables/category_summary.csv"
test -s "$project/societal_impact/output/affected_parties.tsv"
echo 'Passed: complete workflow from another directory; all four charts and analysis outputs exist.'
cp "$project/cleaned.csv" "$tmp/once.csv"
bash "$project/run.sh" > "$tmp/console.txt" 2>&1
cmp "$tmp/once.csv" "$project/cleaned.csv"
echo 'Passed: repeated full workflow preserves cleaned content.'
