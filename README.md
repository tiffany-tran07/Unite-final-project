# Unite-final-project
Final project for CS 131

See **README.txt** for complete setup, dependencies, execution order, and directory contents. Run the complete workflow with `./run.sh` after setup; its transcript is saved to `logs/run.log`.

Run cleaning only with Bash and standard AWK (no Python or dependencies):

```bash
bash analyze.sh incidents.csv
bash tests/test_cleaning.sh
```

The original file is investigated before cleaning. Each run overwrites four outputs:

- `cleaned.csv`: normalized, structurally readable records.
- `report.txt`: indented investigation/cleaning summaries, missing-value counts, duplicate checks, inconsistency examples, suspicious-value evidence, and before/after statistics.
- `issues.csv`: record number, ID, field, original/cleaned values, issue, and action. Includes routine corrections and unresolved review flags.
- `rejected.csv`: structurally broken records and later exact/content duplicates, with IDs and rejection reasons. Duplicate entries reference the first retained record and its ID. Each rejected record is saved once.

Routine cleaning trims selected fields, uppercases categorical values, standardizes pipe separators, joins multiline fields, and reserializes CSV quoting. Punctuation is preserved; only `NEAR MISS` and `NEAR-MISS` are explicitly mapped to `NEAR_MISS`. Unknown values are logged and their records quarantined rather than guessed. Optional fields may be empty/null, except the four list fields allow empty values but reject literal null and empty/duplicate items. Location, sector, classifier model, and classifier reason remain unrestricted.

Readable records with questionable values are retained for review, except later exact duplicates or records identical in columns 2-23 are quarantined. Any record still failing field validation after normalization is automatically quarantined by `analyze.sh`, regardless of ID. Each failed field is logged with action `rejected validation error`; `rejected.csv` preserves the original record and combined reasons. This excludes three records in the supplied source. Chronology and unusual-text-length warnings alone do not cause rejection. Rejections and reasons are saved in `rejected.csv` and `issues.csv`. Comparisons use parsed content before normalization; the first occurrence is retained. Duplicate IDs with different content and repeated titles remain review candidates, not automatic rejections. Spelling/case/spacing/punctuation inconsistency checks apply only to category, severity, and recordType; unknown enum abbreviations are flagged rather than guessed. Text-length flags use explicit thresholds: title <10 or >300 characters; summary <30 or >5000. Dates after the current UTC time or in questionable chronological order are also flagged.

Diagnostic CSVs escape embedded control characters as `\n`, `\r`, `\t`, and backslashes as `\\` to keep each entry on one physical line. Record numbers exclude the header and refer to reconstructed CSV records, not physical lines. Malformed records are counted separately and cannot reliably contribute field-level statistics. The raw pre-cleaning physical-line total remains the untouched input count from `wc -l`, including the header and continuation lines. The separate CSV before/after comparison uses logical data records on both sides, excluding the header, so it measures record retention rather than newline joining. Before/after formatting counts include newline joining; remaining invalid values are not claimed as fixed. Source facts and encoding corruption are not verified.

The analysis-readiness section separates INCIDENT records from research, commentary, and other record types. It reports date ranges, incident-year coverage, valid category/severity combinations, and supporting-field coverage for all records and INCIDENT-only records. Availability means nonmissing and passing existing checks, not factual verification. Issue-entry counts are distinguished from distinct affected records. Only error-bearing or changed per-column checks are repeated in the cleaning section.

The tests check structural and automatic field-validation quarantine, retained chronology/text warnings, confidence bounds, ID/list rules, duplicate handling, normalization, and idempotence. `tests/test_workflow.sh` checks logged failures for missing input, malformed headers, and missing Python dependencies, then runs the complete workflow twice from another directory using synthetic data. Tests use temporary directories and preserve submitted outputs.
