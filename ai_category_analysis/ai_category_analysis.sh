#!/usr/bin/env bash

# Subquestion 2:
# Which categories of AI incidents are associated with the highest severity?
#
# Usage:
# bash ai_category_analysis/ai_category_analysis.sh
# bash ai_category_analysis/ai_category_analysis.sh path/to/input.csv
#
# The default input is cleaned.csv in the project root.
set -u
set -o pipefail

# Find the project and script directories
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PROJECT_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)

# File and folder names
# Allow zero or one input-file argument
if [[ $# -gt 1 ]]; then
    printf 'Usage: %s [input_csv]\n' "$0" >&2
    exit 2
fi

if [[ $# -eq 1 ]]; then
    input_file="$1"
else
    input_file="$PROJECT_DIR/cleaned.csv"
fi


output_folder="$SCRIPT_DIR/tables"
log_dir="$SCRIPT_DIR/logs"
log_file="$log_dir/ai_category_analysis.log"

INCIDENT_FILE="$output_folder/incidents_category_severity.csv"
CATEGORY_FILE="$output_folder/incidents_by_category.csv"
SEVERITY_FILE="$output_folder/severity_by_category.csv"
SERIOUS_FILE="$output_folder/high_critical_by_category.csv"
CATEGORY_SUMMARY_FILE="$output_folder/category_summary.csv"
SUMMARY_FILE="$output_folder/summary.txt"

# Create output directories
mkdir -p "$output_folder" "$log_dir" || exit 1

# Save terminal output and errors to the log file
exec > >(tee "$log_file") 2>&1

fail() {
    printf 'ERROR: %s\n' "$1" >&2
    exit 1
}

printf 'AI incident category analysis\n'
printf 'Started: %s\n\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

# Check that the input file exists
if [[ ! -f "$input_file" ]]; then
    fail "Input file not found: $input_file"
fi

if [[ ! -r "$input_file" ]]; then
    fail "Input file is not readable: $input_file"
fi

if [[ ! -s "$input_file" ]]; then
    fail "Input file is empty: $input_file"
fi

printf 'Input file: %s\n' "$input_file"
printf 'Output folder: %s\n\n' "$output_folder"


# Extract category and severity from INCIDENT records
# Field 9  = category
# Field 10 = severity
# Field 23 = recordType

awk -F'","' '
NR == 1 {
    print "category,severity"
    next
}

NF == 23 {
    record_type = $23
    gsub(/["\r]/, "", record_type)

    if (record_type == "INCIDENT") {
        category = $9
        severity = $10

        gsub(/["\r]/, "", category)
        gsub(/["\r]/, "", severity)

        print category "," severity
    }
}
' "$input_file" > "$INCIDENT_FILE" \
|| fail "Could not extract incident records"

# Count incident records
incident_count=$(tail -n +2 "$INCIDENT_FILE" | wc -l | tr -d '[:space:]')

printf 'Total incident records: %s\n' "$incident_count"

if [[ "$incident_count" -eq 0 ]]; then
    fail "No INCIDENT records were found"
fi

# Check the expected number of incidents
if [[ "$incident_count" -ne 1900 ]]; then
    printf 'WARNING: Expected 1900 incidents, but found %s.\n' "$incident_count"
fi

# Check for missing category or severity values
missing_values=$(awk -F',' '
NR > 1 && ($1 == "" || $2 == "") {
    missing++
}
END {
    print missing + 0
}
' "$INCIDENT_FILE")

printf 'Rows missing category or severity: %s\n' "$missing_values"

if [[ "$missing_values" -ne 0 ]]; then
    fail "Missing category or severity values detected"
fi

# Count incidents by category
{
    printf 'category,incidents\n'

    awk -F',' '
    NR > 1 {
        category[$1]++
    }
    END {
        for (cat in category) {
            print cat "," category[cat]
        }
    }
    ' "$INCIDENT_FILE" \
    | sort -t',' -k2,2nr

} > "$CATEGORY_FILE" \
|| fail "Could not create category table"

# Calculate severity distribution within each category
{
    printf 'category,severity,incidents,share_pct\n'

    awk -F',' '
    NR > 1 {
        count[$1 "," $2]++
        total[$1]++
    }

    END {
        for (key in count) {
            split(key, parts, ",")

            category = parts[1]
            severity = parts[2]
            share = 100 * count[key] / total[category]

            printf "%s,%s,%d,%.1f\n",
                category,
                severity,
                count[key],
                share
        }
    }
    ' "$INCIDENT_FILE" \
    | sort -t',' -k1,1 -k2,2

} > "$SEVERITY_FILE" \
|| fail "Could not create severity table"

# Calculate HIGH/CRITICAL percentage by category
{
    printf 'category,total_incidents,high_or_critical,share_pct\n'

    awk -F',' '
    NR > 1 {
        total[$1]++

        if ($2 == "HIGH" || $2 == "CRITICAL") {
            serious[$1]++
        }
    }

    END {
        for (category in total) {
            serious_count = serious[category] + 0
            share = 100 * serious_count / total[category]

            printf "%s,%d,%d,%.1f\n",
                category,
                total[category],
                serious_count,
                share
        }
    }
    ' "$INCIDENT_FILE" \
    | sort -t',' -k4,4nr

} > "$SERIOUS_FILE" \
|| fail "Could not create HIGH/CRITICAL table"

# Create one consolidated table for the report
{
    printf 'category,total_incidents,critical,high,medium,low,high_or_critical,share_pct\n'

    awk -F',' '
    NR > 1 {
        category = $1
        severity = $2

        total[category]++

        if (severity == "CRITICAL")
            critical[category]++

        if (severity == "HIGH")
            high[category]++

        if (severity == "MEDIUM")
            medium[category]++

        if (severity == "LOW")
            low[category]++

        if (severity == "HIGH" || severity == "CRITICAL")
            serious[category]++
    }

    END {
        for (category in total) {
            critical_count = critical[category] + 0
            high_count = high[category] + 0
            medium_count = medium[category] + 0
            low_count = low[category] + 0
            serious_count = serious[category] + 0

            share = 100 * serious_count / total[category]

            printf "%s,%d,%d,%d,%d,%d,%d,%.1f\n",
                category,
                total[category],
                critical_count,
                high_count,
                medium_count,
                low_count,
                serious_count,
                share
        }
    }
    ' "$INCIDENT_FILE" \
    | sort -t',' -k2,2nr

} > "$CATEGORY_SUMMARY_FILE" \
|| fail "Could not create consolidated category summary"

# Create a human-readable summary file
{
    printf 'AI incident category analysis\n'
    printf 'Completed: %s\n\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

    printf 'Total incident records: %s\n' "$incident_count"
    printf 'Rows missing category or severity: %s\n\n' "$missing_values"

    printf 'Generated files:\n'
    printf '%s\n' \
        "$INCIDENT_FILE" \
        "$CATEGORY_FILE" \
        "$SEVERITY_FILE" \
        "$SERIOUS_FILE" \
        "$CATEGORY_SUMMARY_FILE"
} > "$SUMMARY_FILE" \
|| fail "Could not create summary file"

printf '\nGenerated output files:\n'
printf '%s\n' \
    "$INCIDENT_FILE" \
    "$CATEGORY_FILE" \
    "$SEVERITY_FILE" \
    "$SERIOUS_FILE" \
    "$SUMMARY_FILE" \
    "$CATEGORY_SUMMARY_FILE"

printf '\nRun completed successfully.\n'
printf 'Log file: %s\n' "$log_file"