#!/bin/sh
# Subquestion 1: How have AI incidents evolved over time?
#
# Reads cleaned.csv and makes small summary tables in ai_evolution/tables/.
# The stats test is in ai_evolution_stats.py and the charts are in ai_evolution_charts.py.
#
# Run it from the main project folder (where cleaned.csv is):
#   sh ai_evolution/ai_evolution_analysis.sh

set -eu
input_file=cleaned.csv
[ -r "$input_file" ] && [ -s "$input_file" ] || { echo "ERROR: cleaned.csv is missing, unreadable or empty." >&2; exit 1; }
output_folder=ai_evolution/tables
mkdir -p $output_folder

# ===========================================================================
# STEP 1: pull out just the incidents
# ===========================================================================
# every value in cleaned.csv is wrapped in quotes, like "a","b","c"
# so if we split on "," (quote comma quote) we get the columns.
# (3 research papers have "," inside their text so they get split wrong,
#  but we skip anything that isnt exactly 23 columns and they arent incidents anyway)
#
# columns we use:  4 = dateOccurred   8 = sourceName   9 = category
#                 10 = severity       23 = recordType
# the last column still has the closing quote on it, so we check for INCIDENT"
#
# we only keep recordType INCIDENT - research papers, commentary, CVEs etc
# arent real-world incidents
awk -F'","' '
NR == 1 { print "year,month,severity,category,source" }
NR > 1 && NF == 23 && $23 == "INCIDENT\"" {
    year = substr($4, 1, 4)    # dateOccurred looks like 2025-03-14T00:00:00.000Z
    month = substr($4, 6, 2)
    print year "," month "," $10 "," $9 "," $8
}' $input_file > $output_folder/incidents_only.csv

# find the newest year and month in the data (2026 and 10 = October)
# 2026 isnt over yet in the data so we need to know where it stops
latest_year=$(tail -n +2 $output_folder/incidents_only.csv | cut -d, -f1 | sort | tail -1)
[ -n "$latest_year" ] || { echo "ERROR: No INCIDENT records found." >&2; exit 1; }
latest_month=$(grep "^$latest_year," $output_folder/incidents_only.csv | cut -d, -f2 | sort | tail -1)

# ===========================================================================
# STEP 2: incidents per year + change from the year before
# ===========================================================================
# (sub-subquestions 1 and 3)
awk -F, -v latest_year=$latest_year '
NR > 1 {
    count[$1]++
    if (first_year == "" || $1 < first_year) first_year = $1
}
END {
    print "year,incidents,change,pct_change,partial_year"
    for (year = first_year; year <= latest_year; year++) {
        incidents = count[year] + 0

        # first year has nothing before it to compare to
        if (year == first_year) {
            change = ""
            percent = ""
        } else {
            change = incidents - previous
            if (previous > 0) percent = sprintf("%.1f", 100 * change / previous)
            else percent = ""
        }

        if (year == latest_year) partial = "yes"
        else partial = "no"

        print year "," incidents "," change "," percent "," partial
        previous = incidents
    }
}' $output_folder/incidents_only.csv > $output_folder/incidents_by_year.csv

# ===========================================================================
# STEP 3: same months every year (fair comparison for the partial year)
# ===========================================================================
# the data stops in October 2026, so comparing all of 2025 to part of 2026
# isnt fair. here we only count January through October for every year.
awk -F, -v latest_year=$latest_year -v latest_month=$latest_month '
NR > 1 && $2 + 0 <= latest_month + 0 { count[$1]++ }
END {
    print "year,incidents_same_months,change,pct_change"
    for (year = 2015; year <= latest_year; year++) {
        incidents = count[year] + 0
        if (year == 2015) {
            change = ""
            percent = ""
        } else {
            change = incidents - previous
            percent = previous > 0 ? sprintf("%.1f", 100 * change / previous) : ""
        }
        print year "," incidents "," change "," percent
        previous = incidents
    }
}' $output_folder/incidents_only.csv > $output_folder/incidents_ytd.csv

# ===========================================================================
# STEP 4: severity per year (sub-subquestion 2)
# ===========================================================================
# years before 2015 only have a few incidents each, so we group them together
# as "pre-2015" - otherwise the percentages jump around a lot

# 4a: % of CRITICAL / HIGH / MEDIUM / LOW in each year
awk -F, -v latest_year=$latest_year '
NR > 1 {
    year = $1
    if (year < 2015) year = "pre-2015"
    count[year "," $3]++
    total[year]++
}
END {
    print "year,severity,count,share_pct"
    years = "pre-2015"
    for (y = 2015; y <= latest_year; y++) years = years " " y
    number_of_years = split(years, year_list, " ")   # split gives back how many pieces there are
    split("CRITICAL HIGH MEDIUM LOW", severity_list, " ")

    for (i = 1; i <= number_of_years; i++) {
        year = year_list[i]
        if (!total[year]) continue
        for (s = 1; s <= 4; s++) {
            severity = severity_list[s]
            n = count[year "," severity] + 0
            printf "%s,%s,%d,%.1f\n", year, severity, n, 100 * n / total[year]
        }
    }
}' $output_folder/incidents_only.csv > $output_folder/severity_by_year.csv

# 4b: just the % that are HIGH or CRITICAL (the "serious" ones)
awk -F, -v latest_year=$latest_year '
NR > 1 {
    year = $1
    if (year < 2015) year = "pre-2015"
    total[year]++
    if ($3 == "HIGH" || $3 == "CRITICAL") serious[year]++
}
END {
    print "year,incidents,high_or_critical,share_pct"
    if (total["pre-2015"]) printf "pre-2015,%d,%d,%.1f\n", total["pre-2015"], serious["pre-2015"], 100 * serious["pre-2015"] / total["pre-2015"]
    for (year = 2015; year <= latest_year; year++) if (total[year])
        printf "%d,%d,%d,%.1f\n", year, total[year], serious[year], 100 * serious[year] / total[year]
}' $output_folder/incidents_only.csv > $output_folder/high_critical_share.csv

# ===========================================================================
# STEP 5: what kinds of incidents are the serious ones? (2022 onward)
# ===========================================================================
# 2022 is when the big increase starts. this counts the HIGH/CRITICAL
# incidents by category so we can say where most of them come from.
echo "category,serious_incidents,pct_of_serious" > $output_folder/serious_incidents_by_category.csv
awk -F, '
NR > 1 && $1 >= 2022 && ($3 == "HIGH" || $3 == "CRITICAL") {
    count[$4]++
    total++
}
END {
    for (category in count)
        printf "%s,%d,%.1f\n", category, count[category], 100 * count[category] / total
}' $output_folder/incidents_only.csv | sort -t, -k2 -nr >> $output_folder/serious_incidents_by_category.csv

# ===========================================================================
# print a quick summary (also saved to summary.txt)
# ===========================================================================
{
    echo "How AI incidents changed over time"
    echo "  Incidents: $(tail -n +2 $output_folder/incidents_only.csv | wc -l | tr -d ' ')"
    echo "  From AI Incident Database: $(grep -c ',AI Incident Database$' $output_folder/incidents_only.csv || true)"
    echo "  Data ends: $latest_year-$latest_month (so $latest_year is a partial year)"
    echo
    echo "Incidents per year (year, count, change, % change, partial?):"
    tail -n +2 $output_folder/incidents_by_year.csv | awk -F, '$1 >= 2015'
    echo
    echo "Biggest increases (full years only):"
    grep ',no$' $output_folder/incidents_by_year.csv | sort -t, -k3 -nr | head -3
    echo
    echo "Same months (Jan-$latest_month) each year:"
    tail -n +2 $output_folder/incidents_ytd.csv | awk -F, '$1 >= 2022'
    echo
    echo "% HIGH or CRITICAL by year:"
    tail -n +2 $output_folder/high_critical_share.csv
    echo
    echo "Next: .venv/bin/python ai_evolution/ai_evolution_stats.py"
} | tee $output_folder/summary.txt
