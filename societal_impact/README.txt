CS131 Final Project – Societal Impact Analysis

Research Question
-------------------

Who is most affected by AI incidents, and how does incident severity vary among affected parties?

Requirements
------------

- Bash
- Python 3
- Standard Unix command-line tools
- cleaned.csv

How to Run
----------

From the societal_impact directory, execute:

chmod +x analyze_impact.sh

./analyze_impact.sh ../cleaned.csv

The input file path can be changed depending on the location of the cleaned dataset.

Output Files
------------

- output/affected_parties.tsv: Incident counts and percentages for each affected party.
- output/severity_distribution.tsv: Distribution of LOW, MEDIUM, HIGH and CRITICAL incidents for each affected party.
- logs/impact.log: Processing information, validation results and errors.

Implementation
---------------
Python is used only to parse the CSV file because it contains quoted fields with embedded commas. All subsequent analysis is performed using Unix tools.

The script filters actual incident records, separates affected-party labels, removes duplicate entries and excludes abstract concepts before calculating frequencies, percentages and severity distributions.

Intermediate files are automatically removed after successful execution.

Reproducibility
-----------------
The script can be executed repeatedly without duplicating results. Identical output checksums were obtained across repeated executions using the same input dataset.

Limitations
------------

Affected-party labels may overlap, some records contain missing information, and abstract concepts are excluded using manually defined filtering rules. Percentages are calculated using all incident records as the denominator.
