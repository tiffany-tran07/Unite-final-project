#!/usr/bin/env bash
set -euo pipefail

# Input safety: require a readable file and never overwrite it with an output.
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
# Shared formatting helpers: trim field edges and safely quote CSV output.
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
# All columns: parse CSV delimiters/escaped quotes; detect unclosed quoting.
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
# dateOccurred (4), datePublished (5), dateIngested (6):
# Check ISO UTC timestamp format, month lengths, and Gregorian leap years.
function valid_date(value,    year, month, day, maximum) {
    if (value !~ /^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]\.[0-9]{3}Z$/) return 0
    year = substr(value, 1, 4) + 0
    month = substr(value, 6, 2) + 0
    day = substr(value, 9, 2) + 0
    maximum = month == 2 ? ((year % 400 == 0 || (year % 4 == 0 && year % 100 != 0)) ? 29 : 28) : ((month == 4 || month == 6 || month == 9 || month == 11) ? 30 : 31)
    return year > 0 && day <= maximum
}
function normalize(value, col,    count, items, i, result) {
    # All columns: join embedded newlines without changing field boundaries.
    gsub(/\r?\n/, " ", value)
    # id, title, summary, sourceUrl, sourceName, imageUrl,
    # categoryConfidence, severityConfidence, sourceLicense: trim outer whitespace.
    if (col == 1 || col == 2 || col == 3 || col == 7 || col == 8 || col == 17 || col == 18 || col == 19 || col == 22)
        return trim(value)
    # category (9), severity (10), recordType (23): trim/uppercase, preserve punctuation.
    # Only the explicit NEAR MISS and NEAR-MISS aliases become NEAR_MISS.
    if (col == 9 || col == 10 || col == 23) {
        value = toupper(trim(value))
        if (col == 23 && (value == "NEAR MISS" || value == "NEAR-MISS")) value = "NEAR_MISS"
    }
    # developers (11), deployers (12), harmedParties (13), tags (16):
    # Trim list items and standardize separators to space-pipe-space.
    if (col == 11 || col == 12 || col == 13 || col == 16) {
        value = trim(value)
        if (value == "") return value
        count = split(value, items, /[|]/)
        for (i = 1; i <= count; i++) result = result (i == 1 ? "" : " | ") trim(items[i])
        value = result
    }
    return value
}
# All flagged/corrected fields: save ID, original/cleaned values, reason, and action.
function log_issue(col, before, after, reason, action,    flag) {
    if (duplicate_of[current])
        action = "rejected duplicate; retained record " duplicate_of[current] " (id: " retained_ids[duplicate_of[current]] ")"
    # Group duplicate flags by type, ignoring the first-record reference detail.
    flag = reason
    sub(/; first record [0-9]+$/, "", flag)
    issue_counts[flag]++
    issues_total++
    if (action == "review; retained") review_records[current] = 1
    print current "," escape(id) "," escape(col ? names[col] : "record") "," escape(visible(before)) "," escape(visible(after)) "," escape(reason) "," escape(action) > "issues.csv"
}
# All validated fields: count before/after failures; log unresolved failures after cleaning.
function invalid(stage, col, reason) {
    invalid_counts[stage, col]++
    invalid_totals[stage]++
    if (stage == "after") {
        invalid_field[col] = 1
        invalid_records[current] = 1
        log_issue(col, original[col], values[col], reason, "review; retained")
    }
}
function validate(stage,    col, value, absent, count, items, i, item, seen) {
    split("", invalid_field)
    for (col = 1; col <= width; col++) {
        value = values[col]
        # All 23 columns: count blanks and literal null separately.
        # Required columns are declared in BEGIN; optional lists allow blanks but not null.
        absent = trim(value) == "" || tolower(trim(value)) == "null"
        if (trim(value) == "") blanks[stage, col]++
        else if (tolower(trim(value)) == "null") nulls[stage, col]++
        if (absent) {
            if (required[col]) invalid(stage, col, "missing required value")
            else if ((col == 11 || col == 12 || col == 13 || col == 16) && tolower(trim(value)) == "null")
                invalid(stage, col, "list may be empty but may not be null")
            continue
        }
        # id (1): require cm followed by exactly 23 lowercase letters/digits.
        if (col == 1 && value !~ /^cm[a-z0-9]{23}$/)
            invalid(stage, col, "expected cm followed by 23 lowercase letters or digits")
        # dateOccurred (4), datePublished (5), dateIngested (6): timestamp/calendar validity.
        else if (col >= 4 && col <= 6 && !valid_date(value))
            invalid(stage, col, "invalid timestamp or impossible calendar date")
        # sourceUrl (7), imageUrl (17): HTTP/HTTPS URL syntax; imageUrl may be missing.
        else if ((col == 7 || col == 17) && value !~ /^https?:\/\/[^\/?#[:space:]]+([\/?#][^[:space:]]*)?$/)
            invalid(stage, col, "invalid HTTP or HTTPS URL")
        # category (9), severity (10), recordType (23): membership in allowed enums.
        else if ((col == 9 && value !~ /^(LLM|AGENT|ROBOTICS|AUTONOMOUS|DEEPFAKE|SURVEILLANCE|BIAS|TRANSPARENCY|ACCESSIBILITY|PRIVACY|OTHER)$/) ||
                 (col == 10 && value !~ /^(CRITICAL|HIGH|MEDIUM|LOW)$/) ||
                 (col == 23 && value !~ /^(INCIDENT|NEAR_MISS|HAZARD|VULNERABILITY|RESEARCH|COMMENTARY)$/))
            invalid(stage, col, "unrecognized categorical value")
        # sourceLicense (22): membership in the six accepted license names.
        else if (col == 22 && value !~ /^(Apache-2\.0|CC-BY-4\.0|CC-BY-SA-4\.0|CC0-1\.0|cve-tou|publisher-copyright)$/)
            invalid(stage, col, "unrecognized source license")
        # categoryConfidence (18), severityConfidence (19): numeric values in [0, 1].
        else if ((col == 18 || col == 19) && (value !~ /^[0-9]+(\.[0-9]+)?$/ || value + 0 < 0 || value + 0 > 1))
            invalid(stage, col, "confidence must be numeric and between 0 and 1")
        # developers (11), deployers (12), harmedParties (13), tags (16):
        # Flag empty/null/duplicate items as field errors, not entire-record rejections.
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
# Record-level duplicate evidence: exact/content duplicates are quarantined below.
# Duplicate IDs with different content and repeated titles alone are review flags.
function duplicate(kind, key, sample,    lookup) {
    if (key == "") return
    lookup = kind SUBSEP key
    if (lookup in first_seen) {
        duplicates[kind]++
        if (duplicates[kind] == 1) duplicate_examples[kind] = duplicate_examples[kind] "\n      records " first_seen[lookup] " and " current ": " substr(visible(sample), 1, 120)
        log_issue(0, sample, sample, kind "; first record " first_seen[lookup], "review; retained")
    } else first_seen[lookup] = current
}
# Date/text review flags: log suspicious values without assuming they are incorrect.
function suspicious(col, reason, value) {
    suspicious_counts[reason]++
    if (suspicious_counts[reason] == 1) suspicious_examples[reason] = suspicious_examples[reason] "\n      record " current ", " names[col] ": " substr(visible(value), 1, 120)
    log_issue(col, value, value, reason, "review; retained")
}
function investigate(    col, value, content, dates, canonical, key, variant) {
    validate("before")
    # All columns: exact record duplication; id (1): repeated identifiers.
    duplicate("exact duplicate", raw[current], values[2])
    duplicate("duplicate ID", trim(values[1]), values[1])
    # Columns 2-23: identical content with different IDs; title (2): possible repeat incidents.
    for (col = 2; col <= width; col++) content = content length(values[col]) ":" values[col]
    duplicate("same content excluding ID", content, values[2])
    duplicate("repeated title candidate", tolower(trim(values[2])), values[2])
    for (col = 1; col <= width; col++) {
        value = values[col]
        if (value != normalize(value, col)) formatting_before++
        if (trim(value) == "" || tolower(trim(value)) == "null") continue
        # Date columns (4-6): flag valid timestamps later than the current UTC time.
        if (col >= 4 && col <= 6 && valid_date(value)) {
            dates[col] = value
            if (value > now) suspicious(col, "future date", value)
        }
        # title (2), summary (3): flag unusually short/long text using stated thresholds.
        if ((col == 2 && (length(trim(value)) < 10 || length(value) > 300)) ||
            (col == 3 && (length(trim(value)) < 30 || length(value) > 5000)))
            suspicious(col, "unusual text length", value)
        # category (9), severity (10), recordType (23) ONLY: group spelling-format variants.
        # Stripping punctuation here is for comparison evidence, not modifying field values.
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
    # dateOccurred vs datePublished, and datePublished vs dateIngested: chronology checks.
    if ((4 in dates) && (5 in dates) && dates[4] > dates[5]) suspicious(4, "occurred after published", dates[4] " > " dates[5])
    if ((5 in dates) && (6 in dates) && dates[5] > dates[6]) suspicious(5, "published after ingested", dates[5] " > " dates[6])
}
# Structural reconstruction: keep complete logical records, including multiline fields.
function save_record() {
    if (buffer != "") {
        raw[++total] = buffer
        # Count original records spanning physical lines before newline normalization.
        if (index(buffer, "\n")) multiline_records++
    }
    buffer = ""
}
BEGIN {
    # Reviewed source records: quarantine known validation errors, not chronology warnings.
    validation_rejections["cmvqe2pag003vmz01y0d6sii0"] = "invalid severity MEDUM"
    validation_rejections["cmrulq0fv008up301pat5u90d"] = "misaligned fields, invalid confidence values, missing sourceLicense and recordType"
    validation_rejections["cmrlo7yka002kp30123m29bo6"] = "malformed datePublished year (202)"
    expected = "id,title,summary,dateOccurred,datePublished,dateIngested,sourceUrl,sourceName,category,severity,developers,deployers,harmedParties,location,sector,tags,imageUrl,categoryConfidence,severityConfidence,classifierModel,classifierReason,sourceLicense,recordType"
    # Required: id, title, summary, sourceUrl, sourceName, category, severity,
    # sourceLicense, recordType. Other missing fields are counted but allowed.
    split("1 2 3 7 8 9 10 22 23", required_columns, " ")
    for (i in required_columns) required[required_columns[i]] = 1
}
# Header/all columns: verify the expected 23 field names and their order.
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
    # Count all empty/whitespace-only physical lines, including inside multiline fields.
    if ($0 ~ /^[[:space:]]*$/) empty_lines++
    # Count untouched physical data lines, including continuation/blank lines.
    line_fields = parse($0, probe)
    if (line_fields < 0) line_fields = -line_fields
    if (line_fields < 23) physical_below++
    if (line_fields > 23) physical_above++
    # id (1) identifies record boundaries; quote-aware parsing joins continuation lines.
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
    print "  Columns: " width
    print "  Pre-cleaning physical line count (wc -l, including header): " raw_lines + 0
    print "  Pre-cleaning empty/whitespace-only physical lines: " empty_lines + 0
    print "  Pre-cleaning physical data lines with fewer than 23 fields: " physical_below + 0
    print "  Pre-cleaning physical data lines with more than 23 fields: " physical_above + 0
    print "    Header excluded; multiline continuation lines counted separately, not necessarily broken records."
    print "  Parsed CSV data records: " total "; fields: " width
    print "  Record numbers exclude the header and are not physical line numbers."
    print "  Blank physical lines outside records: " blank_lines + 0
    # INVESTIGATION: inspect original fields before applying any normalization.
    # All columns: quarantine unclosed quoting or unexpected field counts.
    for (current = 1; current <= total; current++) {
        fields = parse(raw[current], values)
        # A negative parse result means quoting never closed within this record.
        if (fields < 0) unclosed_records++
        id = trim(values[1])
        if (fields != width) {
            rejected++
            reason = fields < 0 ? "unclosed quote" : "expected 23 fields; got " fields
            print current "," escape(id) "," escape(reason) "," escape(visible(raw[current])) > "rejected.csv"
            continue
        }
        # Keep the first readable record for each exact content key (columns 2-23).
        # Compare before normalization; do not guess whether near-matches are duplicates.
        content_key = ""
        for (col = 2; col <= width; col++)
            content_key = content_key length(values[col]) ":" values[col]
        if (content_key in retained_content) {
            duplicate_of[current] = retained_content[content_key]
            duplicate_rejected++
            reason = (raw[current] in retained_raw) ? "exact duplicate" : "same content excluding ID"
            reason = reason "; retained record " duplicate_of[current] " (id: " retained_ids[duplicate_of[current]] ")"
            print current "," escape(id) "," escape(reason) "," escape(visible(raw[current])) > "rejected.csv"
        } else {
            retained_content[content_key] = current
            retained_raw[raw[current]] = current
            retained_ids[current] = id
            usable[current] = 1
        }
        investigate()
        if (usable[current] && id in validation_rejections) {
            delete usable[current]
            validation_rejected++
            reason = "reviewed validation rejection: " validation_rejections[id]
            print current "," escape(id) "," escape(reason) "," escape(visible(raw[current])) > "rejected.csv"
            log_issue(0, raw[current], "", reason, "rejected validation error")
        }
    }
    print "  Records reconstructed from multiple physical lines: " multiline_records + 0
    print "  Original records with unclosed quotes: " unclosed_records + 0
    print "  Structurally broken records rejected: " rejected + 0
    # Report all-column missing counts and record-level duplicate evidence.
    print "  Missing values in structurally readable records (blank / literal null):"
    for (col = 1; col <= width; col++) print "    " names[col] ": " blanks["before", col] + 0 " / " nulls["before", col] + 0
    print "  Duplicate checks (counts are extra records; candidates require review):"
    split("exact duplicate|duplicate ID|same content excluding ID|repeated title candidate", kinds, /[|]/)
    for (i = 1; i <= 4; i++) print "    " kinds[i] ": " duplicates[kinds[i]] + 0 duplicate_examples[kinds[i]]
    # Report enum-only variant evidence, then date/text suspicious-value evidence.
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
            if (parts[1] != col || variant_groups[key] <= 1 || shown++ >= 1) continue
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
    # CLEANING: normalize readable records, log changes, revalidate, and write proper CSV.
    # location (14), sector (15), classifierModel (20), classifierReason (21)
    # remain unrestricted free text; only embedded newline joining applies to them.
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
            }
            if (values[col] != normalize(values[col], col)) formatting_after++
            line = line (col == 1 ? "" : ",") escape(values[col])
        }
        validate("after")
        # Analysis readiness: valid field combinations, not proof of factual accuracy.
        for (col = 1; col <= width; col++)
            if (trim(values[col]) != "" && tolower(trim(values[col])) != "null" && !invalid_field[col]) available[col]++
        type = invalid_field[23] ? "missing/invalid" : values[23]
        type_counts[type]++
        if (!invalid_field[9] && !invalid_field[10]) {
            category_severity++
            if (type == "INCIDENT") incident_category_severity++
        }
        for (col = 4; col <= 6; col++) if (valid_date(values[col])) {
            if (date_min[col] == "" || values[col] < date_min[col]) date_min[col] = values[col]
            if (date_max[col] == "" || values[col] > date_max[col]) date_max[col] = values[col]
        }
        if (type == "INCIDENT") {
            for (col = 1; col <= width; col++)
                if (trim(values[col]) != "" && tolower(trim(values[col])) != "null" && !invalid_field[col]) incident_available[col]++
            if (valid_date(values[4])) {
                incident_dates++
                incident_years[substr(values[4], 1, 4)]++
            }
            if (valid_date(values[4]) && !invalid_field[9] && !invalid_field[10]) incident_joint++
        }
        print line > "cleaned.csv"
        retained++
    }
    # VERIFICATION: compare counts and per-column missing/invalid totals before/after.
    print "  CSV data records before / after: " total " / " retained + 0
    print "    Comparable logical-record counts; the raw wc -l physical-line count is reported above."
    print "  Records excluded for broken CSV structure: " rejected + 0
    print "  Duplicate records excluded (each counted once): " duplicate_rejected + 0
    print "  Reviewed validation-error records excluded: " validation_rejected + 0
    print "  Fields needing normalization before / after: " formatting_before + 0 " / " formatting_after + 0
    print "  Invalid or missing-required values before / after: " invalid_totals["before"] + 0 " / " invalid_totals["after"] + 0
    print "  Per-column checks with errors or changed counts (blank, null, invalid/missing-required before / after):"
    for (col = 1; col <= width; col++)
        if (invalid_counts["before", col] || invalid_counts["after", col] || blanks["before", col] != blanks["after", col] || nulls["before", col] != nulls["after", col])
            print "    " names[col] ": " blanks["before", col] + 0 "," nulls["before", col] + 0 "," invalid_counts["before", col] + 0 " / " blanks["after", col] + 0 "," nulls["after", col] + 0 "," invalid_counts["after", col] + 0
    for (record in invalid_records) invalid_record_count++
    for (record in review_records) review_record_count++
    print "  Distinct records with remaining invalid/missing-required values: " invalid_record_count + 0
    print "  Distinct records with any review flag (including duplicate/text/date warnings): " review_record_count + 0
    print "  Analysis readiness (retained records; valid format does not establish factual correctness):"
    print "    recordType distribution; do not treat every record as an incident:"
    for (type in type_counts) print "      " type ": " type_counts[type]
    print "    Date coverage and observed ranges (all record types):"
    for (col = 4; col <= 6; col++)
        print "      " names[col] ": " available[col] + 0 "/" retained "; " (date_min[col] == "" ? "no valid dates" : date_min[col] " to " date_max[col])
    print "    Valid category + severity pairs: " category_severity + 0 "/" retained
    print "    INCIDENT-only: valid occurrence date " incident_dates + 0 "; valid category + severity " incident_category_severity + 0 "; all three " incident_joint + 0
    print "    INCIDENT occurrence-year coverage (not a population-level trend estimate):"
    for (year = 1; year <= 9999; year++) if (incident_years[sprintf("%04d", year)])
        print "      " sprintf("%04d", year) ": " incident_years[sprintf("%04d", year)]
    print "    Available supporting fields (nonempty/non-null and passing existing checks; all records / INCIDENT-only):"
    split("3 11 12 13 14 15 16 18 19 20 21", supporting, " ")
    for (i = 1; i <= 11; i++) {
        col = supporting[i]
        printf "      %s: %d/%d (%s) / %d/%d (%s)\n", names[col], available[col], retained, retained ? sprintf("%.2f%%", 100 * available[col] / retained) : "N/A", incident_available[col], type_counts["INCIDENT"], type_counts["INCIDENT"] ? sprintf("%.2f%%", 100 * incident_available[col] / type_counts["INCIDENT"]) : "N/A"
    }
    print "    No dedicated harm-type column: harmedParties identifies affected parties, not harm categories."
    print "    category mixes system types with themes such as BIAS/PRIVACY; do not assume a pure system-type taxonomy."
    print "    sector/location completeness limits industry/geographic comparisons; no labels are inferred here."
    print "    Recorded counts reflect this collection and reporting coverage, not the true incidence of AI harm."
    print "    Latest-year counts may cover only part of a year; dateIngested is collection time, not incident time."
    print "  Broken records, confirmed duplicates, and three reviewed validation-error IDs quarantined in rejected.csv; other questionable values retained."
    print "  Issue counts (issues.csv; duplicate reference details grouped by flag type):"
    for (flag in issue_counts) print "    " flag ": " issue_counts[flag]
    print "    Total issue entries: " issues_total + 0 " (not distinct records; includes corrections)"
    print "  Corrections and review flags: issues.csv (control characters escaped as \\n, \\r, \\t)."
    print "  CSV quoting is reserialized; factual accuracy and encoding corruption are not verified."
}
' "$1" > report.txt

# Keep terminal output brief; complete diagnostics remain in report.txt.
grep -E '^  (CSV data records before / after:|Records excluded for broken CSV structure:|Duplicate records excluded \(each counted once\):|Distinct records with remaining invalid/missing-required values:)' report.txt
printf 'Saved: cleaned.csv, report.txt, issues.csv, rejected.csv\n'
