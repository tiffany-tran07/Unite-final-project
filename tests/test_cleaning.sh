#!/usr/bin/env bash
# Run from anywhere: bash tests/test_cleaning.sh
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
awk '
function escape(value) { gsub(/"/, "\"\"", value); return "\"" value "\"" }
function emit(id, date, confidence, category, type, width,    i, v, line) {
    v[1] = id; v[2] = " A quoted, title "; v[4] = date
    if (id == "cm00000000000000000000003") v[2] = " A quoted,\nmultiline title "
    v[7] = " https://example.com "; v[9] = category; v[10] = " high "
    v[11] = " Google| OpenAI "; v[12] = "Org | Org"; v[13] = "NULL"
    v[18] = confidence; v[22] = "Apache-2.0"; v[23] = type
    for (i = 1; i <= width; i++) line = line (i == 1 ? "" : ",") escape(v[i])
    print line
}
BEGIN {
    print "id,title,summary,dateOccurred,datePublished,dateIngested,sourceUrl,sourceName,category,severity,developers,deployers,harmedParties,location,sector,tags,imageUrl,categoryConfidence,severityConfidence,classifierModel,classifierReason,sourceLicense,recordType"
    print "unattached fragment"
    emit("cm00000000000000000000001", "2024-02-29T00:00:00.000Z", " 0.5 ", " llm ", "near-miss", 23)
    emit("bad-id", "2025-02-29T00:00:00.000Z", "1.2", "L.L.M", "near miss", 23)
    print "cm00000000000000000000002,\"unclosed"
    emit("cm00000000000000000000003", "1900-02-29T00:00:00.000Z", "abc", "LLM!", "NEARMISS", 23)
    emit("cm00000000000000000000004", "", "", "", "", 22)
    emit("cm00000000000000000000005", "", "", "", "", 24)
    emit("cm00000000000000000000001", "2000-02-29T00:00:00.000Z", "null", "L L M", "near_miss", 23)
}' > input.csv
printf '\n   \n' >> input.csv
bash "$root/analyze.sh" input.csv > console.txt
[ "$(awk 'END { print NR }' cleaned.csv)" -eq 5 ]
[ "$(awk 'END { print NR }' rejected.csv)" -eq 5 ]
grep -q 'physical data lines with fewer than 23 fields: 7' report.txt
grep -q 'Records reconstructed from multiple physical lines: 1' report.txt
grep -q 'Original records with unclosed quotes: 1' report.txt
if grep -q 'Structurally broken records before / after' report.txt; then
    echo 'Misleading structural before/after count must be removed' >&2
    exit 1
fi
grep -q 'Pre-cleaning empty/whitespace-only physical lines: 2' report.txt
grep -q 'physical data lines with more than 23 fields: 1' report.txt
grep -q 'unclosed quote' rejected.csv
grep -q 'expected 23 fields; got 22' rejected.csv
grep -q 'invalid timestamp or impossible calendar date' issues.csv
grep -q 'confidence must be numeric and between 0 and 1' issues.csv
grep -q 'expected cm followed by 23' issues.csv
grep -q 'duplicate ID' issues.csv
grep -q 'list may be empty but may not be null' issues.csv
grep -q 'routine normalization.*corrected' issues.csv
grep -q '^    duplicate ID: 1$' report.txt
grep -q '^    invalid timestamp or impossible calendar date: 2$' report.txt
issue_total=$(awk 'END { print NR - 1 }' issues.csv)
grep -q "^    Total issue entries: $issue_total (not distinct records; includes corrections)$" report.txt
grep -q 'Google | OpenAI' cleaned.csv
grep -q 'L.L.M' cleaned.csv
grep -q 'LLM!' cleaned.csv
grep -q 'L L M' cleaned.csv
[ "$(grep -c 'NEAR_MISS' cleaned.csv)" -eq 3 ]
grep -q '^investigation$' report.txt
grep -q '^cleaning$' report.txt
raw_count=$(wc -l < input.csv)
grep -q "Pre-cleaning physical line count (wc -l, including header): $((raw_count))" report.txt
grep -q 'CSV data records before / after: 8 / 4' report.txt
grep -q 'Valid category + severity pairs: 1/4' report.txt
grep -q 'missing/invalid: 1' report.txt
grep -q 'harmedParties: 0/4 (0.00%) / 0/0 (N/A)' report.txt
for field in category severity recordType; do
    grep -q "    $field: .* variant groups" report.txt
done
if grep -qE '(developers|deployers|harmedParties|tags|location|sector): .* variant groups' report.txt; then
    echo 'Inconsistency checks must be restricted to enums' >&2
    exit 1
fi
if grep -q '^  Example:' report.txt; then
    echo 'Routine correction examples should stay in issues.csv only' >&2
    exit 1
fi
[ "$(grep -c '^      records ' report.txt)" -eq 2 ]
[ "$(grep -c '^      Example group:' report.txt)" -eq 2 ]
awk '($0 != "investigation" && $0 != "cleaning" && $0 !~ /^ +/) { exit 1 }' report.txt
# Check specific calendar/number failures and valid leap-year exceptions.
[ "$(grep -c 'dateOccurred.*invalid timestamp' issues.csv)" -eq 2 ]
[ "$(grep -c 'categoryConfidence.*confidence must' issues.csv)" -eq 2 ]
# All cleaned records must retain 23 fields, including titles containing commas.
awk '{ n = 1; q = 0; for (i = 1; i <= length($0); i++) {
    c = substr($0, i, 1); if (c == "\"") q = !q; else if (c == "," && !q) n++
} if (q || n != 23) exit 1 }' cleaned.csv
cp cleaned.csv once.csv
bash "$root/analyze.sh" once.csv > /dev/null
cmp once.csv cleaned.csv
if bash "$root/analyze.sh" cleaned.csv > /dev/null 2>&1; then
    echo 'Expected input/output collision to be rejected' >&2
    exit 1
fi
# Add one exact duplicate and one copy differing only in ID.
cp once.csv duplicates.csv
awk 'NR == 2 { print }' once.csv >> duplicates.csv
awk 'NR == 2 { sub(/^"[^"]*"/, "\"cm99999999999999999999999\""); print }' once.csv >> duplicates.csv
bash "$root/analyze.sh" duplicates.csv > /dev/null
cmp once.csv cleaned.csv
[ "$(awk 'END { print NR - 1 }' rejected.csv)" -eq 2 ]
grep -q 'exact duplicate; retained record 1' rejected.csv
grep -q 'same content excluding ID; retained record 1' rejected.csv
grep -q 'Duplicate records excluded (each counted once): 2' report.txt
grep -q 'CSV data records before / after: 6 / 4' report.txt
grep -q 'rejected duplicate; retained record 1' issues.csv
printf 'Passed: quarantine, duplicate removal, diagnostics, dates, confidence, IDs, lists, conservative punctuation, normalization, indentation, and idempotence.\n'
