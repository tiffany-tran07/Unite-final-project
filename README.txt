AI-INCIDENTS — CS 131 FINAL PROJECT
Julia Husainzada, Yin Phyu Phyu Thaw, Londeka Ngcobo, Tiffany Tran

PURPOSE
Analyze how reported AI incidents changed over time, which categories have
higher severity, and which affected parties appear most often.

REQUIREMENTS
- Bash, AWK, and standard Unix tools (available on macOS/Linux).
- Python 3 and the packages in requirements.txt.
- Google Chrome or Chromium: Kaleido uses it to export Plotly charts as PNGs.
- incidents.csv, the provided modified source dataset, in the project root.
Only cleaning requires no Python packages. The full workflow does require them.

SETUP (run in the project root; internet needed for installation)
  python3 -m venv .venv
  .venv/bin/python -m pip install -r requirements.txt

If Chrome/Chromium is not installed, install Google Chrome, or use:
  .venv/bin/plotly_get_chrome -y

RUN EVERYTHING
  ./run.sh

The runner changes to the project root automatically, uses .venv when present,
and stops on failure. It cleans the source, runs all three analyses, calculates
significance tests, and exports four charts. It replaces generated outputs;
it does not modify incidents.csv. Cleaning can take several minutes.
The complete run transcript, including errors, is saved to logs/run.log.
A successful run ends with "Workflow completed".

RUN INDIVIDUAL STEPS (from the project root, in this order)
  bash analyze.sh incidents.csv
  sh ai_evolution/ai_evolution_analysis.sh
  .venv/bin/python ai_evolution/ai_evolution_stats.py
  .venv/bin/python ai_evolution/ai_evolution_charts.py
  bash ai_category_analysis/ai_category_analysis.sh cleaned.csv
  bash societal_impact/analyze_impact.sh cleaned.csv

DATA AND CLEANING
The input contains 15,936 physical lines, including the header. Multiline CSV
fields mean that physical lines are not the same as records. Quote-aware
parsing reconstructs 5,694 logical data records with 23 columns.

Cleaning joins embedded newlines, trims selected fields, standardizes enum
capitalization and list separators, and validates logical field types.
After normalization, any record that still fails field validation is
automatically quarantined, regardless of its ID. Each failed field is logged
with its reason and rejection action; the original record and all validation
reasons are preserved in rejected.csv. This excludes three source records:
one has an invalid severity, one has invalid/missing fields, and one has a
malformed publication year. The final cleaned dataset has 5,691 records,
including 1,900 labeled INCIDENT. Chronology and text-length warnings alone
are not validation failures and do not cause rejection.

Structurally broken records and later exact/content duplicates would also be
quarantined, but none were found in this source. Chronology, unusual text
length, and repeated-title warnings remain for review. Validation establishes
format and consistency, not factual accuracy. All three analyses filter to
recordType = INCIDENT; other record types remain in cleaned.csv.

DIRECTORY CONTENTS AND OUTPUTS
  run.sh
    Executes the complete workflow and captures its transcript.
  requirements.txt
    Python dependencies for statistics and chart generation.
  incidents.csv
    Original modified input; never overwritten by the workflow.
  analyze.sh
    Investigation, reconstruction, normalization, validation and quarantine.
  cleaned.csv
    Cleaned records used as input to the analyses.
  report.txt
    Human-readable cleaning investigation, before/after counts, validation
    summaries, and analysis-readiness aggregates.
  issues.csv
    Cleaning log: record ID, field, original/cleaned values, reason and action.
    Includes normalization, review warnings and explicit rejection entries.
  rejected.csv
    Quarantined records with identifiers, reasons and original content.
  logs/run.log
    Submitted full-workflow run transcript, including runtime errors if any.

  ai_evolution/
    ai_evolution_analysis.sh: annual counts, changes, severity and coverage.
    ai_evolution_stats.py: two-proportion z-tests using statsmodels.
    ai_evolution_charts.py: Plotly Express charts exported as PNGs.
    tables/: numerical CSV outputs, significance_tests.csv, and summary.txt.
    01_incidents_per_year.png: annual incident counts.
    02_yoy_change.png: annual changes, excluding partial-year 2026.
    03_severity_mix.png: severity percentages by year.
    04_high_critical_share.png: annual HIGH/CRITICAL share.
    report_ai_evolution.md: narrative analysis of time trends.

  ai_category_analysis/
    ai_category_analysis.sh: category frequencies and severity comparisons.
    tables/incidents_category_severity.csv: category/severity pair per incident.
    tables/incidents_by_category.csv: incident totals by category.
    tables/severity_by_category.csv: severity counts and shares per category.
    tables/high_critical_by_category.csv: serious-incident counts and shares.
    tables/category_summary.csv: combined report-ready category table.
    tables/summary.txt: processing and validation summary.
    logs/ai_category_analysis.log: execution and error log.

  societal_impact/
    analyze_impact.sh: splits affected-party labels, removes duplicate
    incident/party/severity combinations, excludes selected abstract concepts,
    and calculates frequencies and severity distributions.
    output/affected_parties.tsv: party counts and percentages of all incidents.
    output/severity_distribution.tsv: severity counts for each party.
    logs/impact.log: validation, missing-information and exclusion counts.
    README.txt: additional instructions for this analysis.

  tests/
    test_cleaning.sh: synthetic cases for parsing, validation, normalization,
    duplicate quarantine and idempotence.
    test_validation_rejections.sh: checks automatic source-data exclusions,
    seven failed-field diagnostics, final totals and idempotence.
    test_workflow.sh: uses a temporary project and synthetic data to check
    missing input, malformed headers, missing Python dependencies, complete
    execution from another directory, chart exports, and repeat runs.

CHECKS
  bash tests/test_cleaning.sh
  bash tests/test_validation_rejections.sh
  PATH="$PWD/.venv/bin:$PATH" bash tests/test_workflow.sh
The full-workflow test requires the Python packages and Chrome described above.
Tests use temporary directories and do not replace submitted outputs. The
source-data integration test can take several minutes.

INTERPRETATION
2026 includes January–October only; compare matching months or exclude it
from full-year growth comparisons. Affected-party percentages can overlap
because one incident may affect multiple parties. Category labels mix system
types and risk themes. Severity labels are source/model assessments, and
reported incidents are not a census of all real-world harm.

The detailed written report PDF is a separate deliverable to be added later.
