#!/bin/bash

# CS 131 Final Project - Affected Parties Analysis

set -euo pipefail

# Locate the script directory
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

OUTPUT_DIR="$SCRIPT_DIR/output"
LOG_DIR="$SCRIPT_DIR/logs"

mkdir -p "$OUTPUT_DIR" "$LOG_DIR"

LOG_FILE="$LOG_DIR/impact.log"

# Start a new log for each run
echo "Analysis started: $(date)" > "$LOG_FILE"

# Validate the input argument
if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <cleaned.csv>" | tee -a "$LOG_FILE" >&2
    exit 1
fi

INPUT="$1"

# Check that the input file exists and is readable
if [ ! -f "$INPUT" ] || [ ! -r "$INPUT" ] || [ ! -s "$INPUT" ]; then
    echo "ERROR: Input file missing, unreadable or empty." | tee -a "$LOG_FILE" >&2
    exit 1
fi

# Check Python availability for CSV parsing
if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: Python 3 is required for CSV parsing." | tee -a "$LOG_FILE" >&2
    exit 1
fi

echo "Input file: $INPUT" >> "$LOG_FILE"
echo "Input validation passed." >> "$LOG_FILE"

echo "Input validation successful."

# Extract required fields using Python
EXTRACTED="$OUTPUT_DIR/extracted.tsv"

if ! python3 -c '
import csv
import sys

with open(sys.argv[1]) as f:
    reader = csv.DictReader(f)

    for row in reader:
        print(row["id"], row["recordType"],
              row["severity"], row["harmedParties"], sep="\t")
' "$INPUT" > "$EXTRACTED" 2>> "$LOG_FILE"
then
    echo "ERROR: CSV extraction failed." | tee -a "$LOG_FILE" >&2
    exit 1
fi

echo "CSV extraction successful." | tee -a "$LOG_FILE" 

# Filter actual AI incidents
INCIDENTS="$OUTPUT_DIR/incidents.tsv"

awk -F'\t' '$2 == "INCIDENT"' "$EXTRACTED" > "$INCIDENTS"

TOTAL=$(wc -l < "$INCIDENTS")

echo "Total incident records: $TOTAL" | tee -a "$LOG_FILE"

if [ "$TOTAL" -eq 0 ]; then
    echo "ERROR: No incident records found." | tee -a "$LOG_FILE" >&2
    exit 1
fi

# Separate affected parties
PARTIES="$OUTPUT_DIR/parties.tsv"

awk -F'\t' '
$4 != "" {
    n = split($4, groups, /[|]/)

    for (i = 1; i <= n; i++) {
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", groups[i])

        if (groups[i] != "")
            print $1 "\t" groups[i] "\t" $3
    }
}' "$INCIDENTS" | sort -u > "$PARTIES"

echo "Affected parties extracted." | tee -a "$LOG_FILE"

# Remove abstract concepts from affected parties
FILTERED="$OUTPUT_DIR/filtered_parties.tsv"

awk -F'\t' '
$2 !~ /(^| )integrity$/ &&
$2 !~ /^(Privacy|Information security|Biometric security|Cybersecurity|Civil rights|Public safety)$/ &&
$2 !~ /^Public trust($| in )/ &&
$2 !~ /^Trust in / &&
$2 !~ /^Journalistic integrity in / &&
$2 !~ /^Political integrity and election fairness$/ &&
$2 !~ /^Privacy and data rights of Gaza residents$/ &&
$2 !~ /^National cybersecurity infrastructure of Ukraine$/ {
    print
}' "$PARTIES" > "$FILTERED"

# Count excluded entries
BEFORE=$(wc -l < "$PARTIES")
AFTER=$(wc -l < "$FILTERED")
REMOVED=$((BEFORE - AFTER))

echo "Abstract concept entries excluded: $REMOVED" | tee -a "$LOG_FILE"

# Count incidents and calculate percentages by affected party

RESULTS="$OUTPUT_DIR/affected_parties.tsv"

echo -e "Count\tPercentage\tAffected Party" > "$RESULTS"

cut -f2 "$FILTERED" | sort | uniq -c |
sort -k1,1nr -k2 |
awk -v total="$TOTAL" '
{
    count = $1
    $1 = ""
    sub(/^ +/, "")
    
    if ($0 ~ /"/) {
       gsub(/"/, "\"\"", $0)
       $0 = "\"" $0 "\""
    }
    printf "%d\t%.2f%%\t%s\n", count, count/total*100, $0
}' >> "$RESULTS"

echo "Affected-party frequency analysis completed." | tee -a "$LOG_FILE"

# Calculate severity distribution by affected party

SEVERITY="$OUTPUT_DIR/severity_distribution.tsv"

echo -e "Total\tLow\tMedium\tHigh\tCritical\tAffected Party" > "$SEVERITY"

awk -F'\t' '
{
    total[$2]++
    severity[$2, $3]++
}
END {
    for (party in total) {
	name = party
   	 if (name ~ /"/) {
        	gsub(/"/, "\"\"", name)
       		name = "\"" name "\""
          }
        printf "%d\t%d\t%d\t%d\t%d\t%s\n",
            total[party],
            severity[party, "LOW"],
            severity[party, "MEDIUM"],
            severity[party, "HIGH"],
            severity[party, "CRITICAL"],
            name
    }
}' "$FILTERED" | sort -t "$(printf '\t')" -k1,1nr -k6 >> "$SEVERITY"

echo "Severity distribution analysis completed." | tee -a "$LOG_FILE"

# Validate severity distribution
if ! awk -F'\t' '
NR > 1 && $1 != ($2 + $3 + $4 + $5) {
    print "ERROR: Severity count mismatch for " $6
    error = 1
}
END {
    exit error+0
}' "$SEVERITY" >> "$LOG_FILE"
then
    echo "ERROR: Severity validation failed." | tee -a "$LOG_FILE" >&2
    exit 1
fi

echo "Severity validation passed." | tee -a "$LOG_FILE"

# Count incidents with missing affected parties
MISSING=$(awk -F'\t' '$4 == "" {count++} END {print count+0}' "$INCIDENTS")

echo "Incidents with missing affected parties: $MISSING" | tee -a "$LOG_FILE"

echo "Analysis completed successfully." | tee -a "$LOG_FILE"
echo "Analysis finished: $(date)" >> "$LOG_FILE"

# Remove intermediate data files
rm -f "$EXTRACTED" "$INCIDENTS" "$PARTIES" "$FILTERED"

echo "Intermediate files removed." | tee -a "$LOG_FILE"
