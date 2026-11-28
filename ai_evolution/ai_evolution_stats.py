"""Significance tests for Subquestion 1 (did severity really change?).

We want to know if the change in the % of HIGH/CRITICAL incidents is real or
could just be random chance. A two-proportion z-test compares two percentages
(ex: 27% in 2022 vs 54% in 2025) and tells us how likely a difference that big
would be by luck. If p < 0.05 we call it significant.

Needs ai_evolution/tables/high_critical_share.csv, so run ai_evolution/ai_evolution_analysis.sh first.
Saves the results to ai_evolution/tables/significance_tests.csv.

How to run:  .venv/bin/python ai_evolution/ai_evolution_stats.py
"""
from pathlib import Path

import pandas as pd
from statsmodels.stats.proportion import proportions_ztest

data_folder = Path("ai_evolution/tables")

# one row per year: how many incidents, and how many of them were HIGH or CRITICAL
severity_by_year = pd.read_csv(data_folder / "high_critical_share.csv")
severity_by_year = severity_by_year[severity_by_year["year"] != "pre-2015"]   # only want real years
severity_by_year["year"] = severity_by_year["year"].astype(int)
severity_by_year = severity_by_year.set_index("year")

latest_year = severity_by_year.index.max()   # 2026 (partial year)
last_full_year = latest_year - 1             # 2025

# the two comparisons we talk about in the report:
#   2022 -> 2025 : when the share of serious incidents went up
#   2025 -> 2026 : when it dropped back down
years_to_compare = [(2022, last_full_year), (last_full_year, latest_year)]

results = []
for start_year, end_year in years_to_compare:
    start = severity_by_year.loc[start_year]
    end = severity_by_year.loc[end_year]

    # we put end_year first so that a positive z means the share went UP
    z_score, p_value = proportions_ztest(
        count=[end["high_or_critical"], start["high_or_critical"]],
        nobs=[end["incidents"], start["incidents"]],
    )

    results.append({
        "from_year": start_year,
        "to_year": end_year,
        "share_from_pct": start["share_pct"],
        "share_to_pct": end["share_pct"],
        "n_from": int(start["incidents"]),   # int() so it prints 111 and not 111.0
        "n_to": int(end["incidents"]),
        "z": round(z_score, 2),
        "p_value": f"{p_value:.2g}",
        "significant_at_0.05": p_value < 0.05,
    })

results_table = pd.DataFrame(results)
results_table.to_csv(data_folder / "significance_tests.csv", index=False)

print("Two-proportion z-tests on HIGH+CRITICAL share")
print(results_table.to_string(index=False))
