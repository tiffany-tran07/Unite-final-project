#!/usr/bin/env bash
# Synthetic tests; all generated outputs stay outside the project.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
awk '
function escape(s) { gsub(/"/, "\"\"", s); return "\"" s "\"" }
function emit(id, field, value, width,    v,i,line) {
    v[1]=id; v[2]=" A quoted, title "; v[3]="A sufficiently detailed incident summary."
    v[4]="2024-02-29T00:00:00.000Z"; v[7]=" https://example.com "
    v[8]="Example source"; v[9]=" llm "; v[10]=" high "
    v[11]=" Google| OpenAI "; v[18]=" 0.5 "; v[22]="Apache-2.0"; v[23]="near-miss"
    if (field) v[field]=value
    for(i=1;i<=width;i++) line=line (i==1 ? "" : ",") escape(v[i])
    print line
}
BEGIN {
    print "id,title,summary,dateOccurred,datePublished,dateIngested,sourceUrl,sourceName,category,severity,developers,deployers,harmedParties,location,sector,tags,imageUrl,categoryConfidence,severityConfidence,classifierModel,classifierReason,sourceLicense,recordType"
    print "unattached fragment"
    emit("cm00000000000000000000001",2," A quoted,\nmultiline title ",23)
    emit("bad-id",0,"",23)
    emit("cm00000000000000000000002",4,"2025-02-29T00:00:00.000Z",23)
    emit("cm00000000000000000000003",18,"1.2",23)
    emit("cm00000000000000000000004",9,"L.L.M",23)
    emit("cm00000000000000000000005",3,"",23)
    emit("cm00000000000000000000006",11,"Org | Org",23)
    emit("cm00000000000000000000007",13,"NULL",23)
    emit("cm00000000000000000000008",0,"",22)
    emit("cm00000000000000000000009",0,"",24)
    print "cm00000000000000000000010,\"unclosed"
    emit("cm00000000000000000000011",5,"2024-01-01T00:00:00.000Z",23)
    emit("cm00000000000000000000012",3,"Short",23)
}' > input.csv
bash "$root/analyze.sh" input.csv > console.txt
[ "$(wc -l < cleaned.csv | tr -d ' ')" -eq 4 ]
[ "$(wc -l < rejected.csv | tr -d ' ')" -eq 12 ]
grep -q 'Records excluded for validation errors: 7' report.txt
grep -q 'Distinct records with remaining invalid/missing-required values: 0' report.txt
grep -q 'Records reconstructed from multiple physical lines: 1' report.txt
grep -q 'unclosed quote' rejected.csv
grep -q 'expected 23 fields; got 22' rejected.csv
grep -q 'expected 23 fields; got 24' rejected.csv
for reason in 'expected cm followed by 23' 'invalid timestamp or impossible calendar date' 'confidence must be numeric' 'unrecognized categorical value' 'missing required value' 'list contains empty, null, or duplicate item' 'list may be empty but may not be null'; do
    grep -q "$reason.*rejected validation error" issues.csv
done
grep -q 'occurred after published.*review; retained' issues.csv
grep -q 'unusual text length.*review; retained' issues.csv
grep -q 'Google | OpenAI' cleaned.csv
grep -q 'NEAR_MISS' cleaned.csv
cp cleaned.csv once.csv
bash "$root/analyze.sh" once.csv > /dev/null
cmp once.csv cleaned.csv
if bash "$root/analyze.sh" cleaned.csv >/dev/null 2>&1; then
    echo 'Input/output collision was not rejected' >&2; exit 1
fi
cp once.csv duplicates.csv
awk 'NR==2 {print}' once.csv >> duplicates.csv
awk 'NR==2 {sub(/^"[^"]*"/, "\"cm99999999999999999999999\""); print}' once.csv >> duplicates.csv
bash "$root/analyze.sh" duplicates.csv >/dev/null
cmp once.csv cleaned.csv
grep -q 'exact duplicate; retained record 1' rejected.csv
grep -q 'same content excluding ID; retained record 1' rejected.csv
grep -q 'Duplicate records excluded (each counted once): 2' report.txt
printf 'Passed: structural and automatic field rejection, retained warnings, normalization, duplicates, and idempotence.\n'
