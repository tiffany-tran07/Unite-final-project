# Unite-final-project
Final project for CS 131

Run with Bash and standard AWK (no Python or dependencies):

```bash
bash analyze.sh incidents.csv
bash tests/test_cleaning.sh
```

The original file is investigated before cleaning. Each run overwrites four outputs:

- `cleaned.csv`: normalized, structurally readable records.
- `report.txt`: indented investigation/cleaning summaries, missing-value counts, duplicate checks, inconsistency examples, suspicious-value evidence, and before/after statistics.
- `issues.csv`: record number, ID, field, original/cleaned values, issue, and action. Includes routine corrections and unresolved review flags.
- `rejected.csv`: structurally broken records, their IDs, and rejection reasons. These are excluded from the cleaned output.

Routine cleaning trims selected fields, uppercases categorical values, standardizes pipe separators, joins multiline fields, and reserializes CSV quoting. Punctuation is preserved; only `NEAR MISS` and `NEAR-MISS` are explicitly mapped to `NEAR_MISS`. Unknown values are flagged rather than guessed. Optional fields may be empty/null, except the four list fields allow empty values but reject literal null and empty/duplicate items. Location, sector, classifier model, and classifier reason remain unrestricted.

Readable records with questionable values are retained for review; duplicates are flagged, not automatically deleted. Repeated titles are only candidates. Spelling/case/spacing/punctuation inconsistency checks apply only to category, severity, and recordType; unknown enum abbreviations are flagged rather than guessed. Text-length flags use explicit thresholds: title <10 or >300 characters; summary <30 or >5000. Dates after the current UTC time or in questionable chronological order are also flagged.

Diagnostic CSVs escape embedded control characters as `\n`, `\r`, `\t`, and backslashes as `\\` to keep each entry on one physical line. Record numbers exclude the header and refer to reconstructed CSV records, not physical lines. Malformed records are counted separately and cannot reliably contribute field-level statistics. The pre-cleaning total is the untouched input count from `wc -l`, including the header and continuation lines; the post-cleaning total counts CSV data records, excluding the header. These use different units, so their difference is not a count of deleted records. The report also gives the parsed original CSV record count. Before/after formatting counts include newline joining; remaining invalid values are not claimed as fixed. Source facts and encoding corruption are not verified.

The test script checks structural quarantine, field-level diagnostics, leap years, confidence bounds, ID validation/duplicates, list rules, conservative punctuation, indentation, and idempotence.
