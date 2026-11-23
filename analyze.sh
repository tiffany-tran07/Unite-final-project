#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || ! -f "$1" || ! -r "$1" ]]; then
    echo "Usage: $0 <readable CSV file>" >&2
    exit 1
fi
for output in cleaned.csv report.txt issues.csv rejected.csv; do
    if [[ "$1" -ef "$output" ]]; then
        echo "Input must be separate from output: $output" >&2
        exit 1
    fi
done

# Capture the untouched input line count before parsing or cleaning.
raw_lines=$(wc -l < "$1")
# Read and investigate the original records before writing any cleaned data.
awk -v raw_lines="$raw_lines" -v now="$(date -u '+%Y-%m-%dT%H:%M:%S.000Z')" '
function trim(value) {
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
    return value
}
function escape(value) {
    gsub(/"/, "\"\"", value)
    return "\"" value "\""
}
function visible(value,    i, char, result) {
    # Escape control characters in review files: one physical line per entry.
    for (i = 1; i <= length(value); i++) {
        char = substr(value, i, 1)
        if (char == "\\") result = result "\\\\"
        else if (char == "\n") result = result "\\n"
        else if (char == "\r") result = result "\\r"
        else if (char == "\t") result = result "\\t"
        else result = result char
    }
    return result
}
function parse(text, values,    i, char, quoted, fields) {
    split("", values)
    fields = 1
    sub(/\r$/, "", text)
    for (i = 1; i <= length(text); i++) {
        char = substr(text, i, 1)
        if (char == "\\" && substr(text, i + 1, 1) == "\"") {
            values[fields] = values[fields] "\""
            i++
        } else if (char == "\"" && quoted && substr(text, i + 1, 1) == "\"") {
            values[fields] = values[fields] "\""
            i++
        } else if (char == "\"") quoted = !quoted
        else if (char == "," && !quoted) fields++
        else values[fields] = values[fields] char
    }
    return quoted ? -fields : fields
}
function valid_date(value,    year, month, day, maximum) {
    if (value !~ /^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]\.[0-9]{3}Z$/) return 0
    year = substr(value, 1, 4) + 0
    month = substr(value, 6, 2) + 0
    day = substr(value, 9, 2) + 0
    maximum = month == 2 ? ((year % 400 == 0 || (year % 4 == 0 && year % 100 != 0)) ? 29 : 28) : ((month == 4 || month == 6 || month == 9 || month == 11) ? 30 : 31)
    return year > 0 && day <= maximum
}
function normalize(value, col,    count, items, i, result) {
    gsub(/\r?\n/, " ", value)
    if (col == 1 || col == 2 || col == 3 || col == 7 || col == 8 || col == 17 || col == 18 || col == 19 || col == 22)
        return trim(value)
    if (col == 9 || col == 10 || col == 23) {
        value = toupper(trim(value))
        if (col == 23 && (value == "NEAR MISS" || value == "NEAR-MISS")) value = "NEAR_MISS"
    }
    if (col == 11 || col == 12 || col == 13 || col == 16) {
        value = trim(value)
        if (value == "") return value
        count = split(value, items, /[|]/)
        for (i = 1; i <= count; i++) result = result (i == 1 ? "" : " | ") trim(items[i])
        value = result
    }
    return value
}
function log_issue(col, before, after, reason, action) {
    print current "," escape(id) "," escape(col ? names[col] : "record") "," escape(visible(before)) "," escape(visible(after)) "," escape(reason) "," escape(action) > "issues.csv"
}
function invalid(stage, col, reason) {
    invalid_counts[stage, col]++
    invalid_totals[stage]++
    if (stage == "after") {
        log_issue(col, original[col], values[col], reason, "review; retained")
    }
}
function validate(stage,    col, value, absent, count, items, i, item, seen) {
    for (col = 1; col <= width; col++) {
        value = values[col]
        absent = trim(value) == "" || tolower(trim(value)) == "null"
        if (trim(value) == "") blanks[stage, col]++
        else if (tolower(trim(value)) == "null") nulls[stage, col]++
        if (absent) {
            if (required[col]) invalid(stage, col, "missing required value")
            else if ((col == 11 || col == 12 || col == 13 || col == 16) && tolower(trim(value)) == "null")
                invalid(stage, col, "list may be empty but may not be null")
            continue
        }
        if (col == 1 && value !~ /^cm[a-z0-9]{23}$/)
            invalid(stage, col, "expected cm followed by 23 lowercase letters or digits")
        else if (col >= 4 && col <= 6 && !valid_date(value))
            invalid(stage, col, "invalid timestamp or impossible calendar date")
        else if ((col == 7 || col == 17) && value !~ /^https?:\/\/[^\/?#[:space:]]+([\/?#][^[:space:]]*)?$/)
            invalid(stage, col, "invalid HTTP or HTTPS URL")
        else if ((col == 9 && value !~ /^(LLM|AGENT|ROBOTICS|AUTONOMOUS|DEEPFAKE|SURVEILLANCE|BIAS|TRANSPARENCY|ACCESSIBILITY|PRIVACY|OTHER)$/) ||
                 (col == 10 && value !~ /^(CRITICAL|HIGH|MEDIUM|LOW)$/) ||
                 (col == 23 && value !~ /^(INCIDENT|NEAR_MISS|HAZARD|VULNERABILITY|RESEARCH|COMMENTARY)$/))
            invalid(stage, col, "unrecognized categorical value")
        else if (col == 22 && value !~ /^(Apache-2\.0|CC-BY-4\.0|CC-BY-SA-4\.0|CC0-1\.0|cve-tou|publisher-copyright)$/)
            invalid(stage, col, "unrecognized source license")
        else if ((col == 18 || col == 19) && (value !~ /^[0-9]+(\.[0-9]+)?$/ || value + 0 < 0 || value + 0 > 1))
            invalid(stage, col, "confidence must be numeric and between 0 and 1")
        if (col == 11 || col == 12 || col == 13 || col == 16) {
            split("", seen)
            count = split(value, items, /[|]/)
            for (i = 1; i <= count; i++) {
                item = trim(items[i])
                if (item == "" || tolower(item) == "null" || (item in seen)) {
                    invalid(stage, col, "list contains empty, null, or duplicate item")
                    break
                }
                seen[item] = 1
            }
        }
    }
}
function duplicate(kind, key, sample,    lookup) {
    if (key == "") return
    lookup = kind SUBSEP key
    if (lookup in first_seen) {
        duplicates[kind]++
        if (duplicates[kind] <= 2) duplicate_examples[kind] = duplicate_examples[kind] "\n      records " first_seen[lookup] " and " current ": " substr(visible(sample), 1, 120)
        log_issue(0, sample, sample, kind "; first record " first_seen[lookup], "review; retained")
    } else first_seen[lookup] = current
}
function suspicious(col, reason, value) {
    suspicious_counts[reason]++
    if (suspicious_counts[reason] <= 2) suspicious_examples[reason] = suspicious_examples[reason] "\n      record " current ", " names[col] ": " substr(visible(value), 1, 120)
    log_issue(col, value, value, reason, "review; retained")
}
function investigate(    col, value, content, dates, canonical, key, variant) {
    validate("before")
    duplicate("exact duplicate", raw[current], values[2])
    duplicate("duplicate ID", trim(values[1]), values[1])
    for (col = 2; col <= width; col++) content = content length(values[col]) ":" values[col]
    duplicate("same content excluding ID", content, values[2])
    duplicate("repeated title candidate", tolower(trim(values[2])), values[2])
    for (col = 1; col <= width; col++) {
        value = values[col]
        if (value != normalize(value, col)) formatting_before++
        if (trim(value) == "" || tolower(trim(value)) == "null") continue
        if (col >= 4 && col <= 6 && valid_date(value)) {
            dates[col] = value
            if (value > now) suspicious(col, "future date", value)
        }
        if ((col == 2 && (length(trim(value)) < 10 || length(value) > 300)) ||
            (col == 3 && (length(trim(value)) < 30 || length(value) > 5000)))
            suspicious(col, "unusual text length", value)
        if (col != 9 && col != 10 && col != 23) continue
        canonical = tolower(value)
        gsub(/[[:punct:][:space:]]/, "", canonical)
        if (canonical == "" || canonical == "null") continue
        key = col SUBSEP canonical
        variant = key SUBSEP value
        if (!(variant in variant_count)) variant_groups[key]++
        variant_count[variant]++
        variant_key[variant] = key
        variant_value[variant] = value
    }
    if ((4 in dates) && (5 in dates) && dates[4] > dates[5]) suspicious(4, "occurred after published", dates[4] " > " dates[5])
    if ((5 in dates) && (6 in dates) && dates[5] > dates[6]) suspicious(5, "published after ingested", dates[5] " > " dates[6])
}
function save_record() {
    if (buffer != "") raw[++total] = buffer
    buffer = ""
}
BEGIN {
    expected = "id,title,summary,dateOccurred,datePublished,dateIngested,sourceUrl,sourceName,category,severity,developers,deployers,harmedParties,location,sector,tags,imageUrl,categoryConfidence,severityConfidence,classifierModel,classifierReason,sourceLicense,recordType"
    split("1 2 3 7 8 9 10 22 23", required_columns, " ")
    for (i in required_columns) required[required_columns[i]] = 1
}
NR == 1 {
    sub(/\r$/, "")
    width = parse($0, names)
    split(expected, expected_names, ",")
    if (width != 23) bad_header = 1
    for (i = 1; i <= 23; i++) if (names[i] != expected_names[i]) bad_header = 1
    if (bad_header) { print "Expected the original 23-column schema." > "/dev/stderr"; exit 1 }
    next
}
{
    if (buffer != "" && /^"?cm[a-z0-9]{23}"?,/) save_record()
    if (buffer == "" && $0 ~ /^[[:space:]]*$/) { blank_lines++; next }
    buffer = buffer (buffer == "" ? "" : "\n") $0
    if (parse(buffer, probe) > 0) save_record()
}
END {
    if (bad_header || NR == 0) {
        if (NR == 0) print "Input is empty." > "/dev/stderr"
        exit 1
    }
    save_record()
    print "record,id,field,original_value,cleaned_value,issue,action" > "issues.csv"
    print "record,id,reason,raw_record" > "rejected.csv"
    print "investigation"
    print "  Pre-cleaning count (wc -l, including header): " raw_lines + 0
    print "  Parsed CSV data records: " total "; fields: " width
    print "  Record numbers exclude the header and are not physical line numbers."
    print "  Blank physical lines outside records: " blank_lines + 0
    for (current = 1; current <= total; current++) {
        fields = parse(raw[current], values)
        id = trim(values[1])
        if (fields != width) {
            rejected++
            reason = fields < 0 ? "unclosed quote" : "expected 23 fields; got " fields
            print current "," escape(id) "," escape(reason) "," escape(visible(raw[current])) > "rejected.csv"
            continue
        }
        usable[current] = 1
        investigate()
    }
    print "  Structurally broken records: " rejected + 0
    print "  Missing values in structurally readable records (blank / literal null):"
    for (col = 1; col <= width; col++) print "    " names[col] ": " blanks["before", col] + 0 " / " nulls["before", col] + 0
    print "  Duplicate checks (counts are extra records; candidates require review):"
    split("exact duplicate|duplicate ID|same content excluding ID|repeated title candidate", kinds, /[|]/)
    for (i = 1; i <= 4; i++) print "    " kinds[i] ": " duplicates[kinds[i]] + 0 duplicate_examples[kinds[i]]
    print "  Enum inconsistency checks (category, severity, recordType only):"
    print "    Case/spacing/punctuation variants are grouped; unknown spellings or abbreviations are flagged, not guessed."
    for (key in variant_groups) if (variant_groups[key] > 1) {
        split(key, parts, SUBSEP)
        inconsistencies[parts[1]]++
    }
    for (col = 1; col <= width; col++) if (col == 9 || col == 10 || col == 23) {
        print "    " names[col] ": " inconsistencies[col] + 0 " variant groups"
        shown = 0
        for (key in variant_groups) {
            split(key, parts, SUBSEP)
            if (parts[1] != col || variant_groups[key] <= 1 || shown++ >= 2) continue
            print "      Example group: " parts[2]
            for (variant in variant_count) if (variant_key[variant] == key)
                print "        " escape(visible(variant_value[variant])) ": " variant_count[variant] " occurrences"
        }
    }
    print "  Suspicious values (review flags, not automatic exclusions):"
    print "    Text thresholds: title <10 or >300 characters; summary <30 or >5000."
    print "    Future dates compared with UTC: " now
    for (reason in suspicious_counts) print "    " reason ": " suspicious_counts[reason] suspicious_examples[reason]
    print "  Invalid or missing-required values: " invalid_totals["before"] + 0
    print "cleaning"
    print expected > "cleaned.csv"
    for (current = 1; current <= total; current++) if (usable[current]) {
        parse(raw[current], values)
        id = trim(values[1])
        line = ""
        for (col = 1; col <= width; col++) {
            original[col] = values[col]
            values[col] = normalize(values[col], col)
            if (original[col] != values[col]) {
                corrections++
                log_issue(col, original[col], values[col], "routine normalization", "corrected")
                if (corrections <= 3) print "  Example: " names[col] ": " substr(visible(original[col]), 1, 100) " -> " substr(visible(values[col]), 1, 100)
            }
            if (values[col] != normalize(values[col], col)) formatting_after++
            line = line (col == 1 ? "" : ",") escape(values[col])
        }
        validate("after")
        print line > "cleaned.csv"
        retained++
    }
    print "  Records before / after: " raw_lines + 0 " / " retained + 0
    print "    Before = wc -l including header and continuation lines; after = CSV data records excluding header."
    print "  Structurally broken records before / after: " rejected + 0 " / 0"
    print "  Fields needing normalization before / after: " formatting_before + 0 " / " formatting_after + 0
    print "  Invalid or missing-required values before / after: " invalid_totals["before"] + 0 " / " invalid_totals["after"] + 0
    print "  Field corrections logged: " corrections + 0
    print "  Per-column checks before / after (blank, null, invalid/missing-required):"
    for (col = 1; col <= width; col++)
        print "    " names[col] ": " blanks["before", col] + 0 "," nulls["before", col] + 0 "," invalid_counts["before", col] + 0 " / " blanks["after", col] + 0 "," nulls["after", col] + 0 "," invalid_counts["after", col] + 0
    print "  Broken records quarantined in rejected.csv; questionable values retained in cleaned.csv."
    print "  Corrections and review flags: issues.csv (control characters escaped as \\n, \\r, \\t)."
    print "  CSV quoting is reserialized; factual accuracy and encoding corruption are not verified."
}
' "$1" | tee report.txt
