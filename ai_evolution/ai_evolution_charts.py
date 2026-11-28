"""Charts for Subquestion 1 (how AI incidents changed over time).

Reads the tables from ai_evolution_analysis.sh and saves 4 charts as PNGs
next to the report, using Plotly Express.

Run from the main project folder (after ai_evolution_analysis.sh):
    .venv/bin/python ai_evolution/ai_evolution_charts.py
"""
import pandas as pd
import plotly.express as px

tables = "ai_evolution/tables/"
charts = "ai_evolution/"

# colors that are still easy to tell apart for colorblind people
BLUE = "#2a78d6"
LIGHT_BLUE = "#b7d3f6"
ORANGE = "#eb6834"
GRAY = "#c3c2b7"

# ---------------------------------------------------------------------------
# Chart 1: incidents per year
# ---------------------------------------------------------------------------
by_year = pd.read_csv(tables + "incidents_by_year.csv")
by_year = by_year[by_year["year"] >= 2010]   # before 2010 there's almost nothing

fig = px.bar(
    by_year,
    x="year",
    y="incidents",
    text="incidents",               # show the number on top of each bar
    color="partial_year",           # 2026 gets a lighter color because it's only Jan-Oct
    color_discrete_map={"no": BLUE, "yes": LIGHT_BLUE},
    title="Reported AI incidents per year (2026 = January–October only)",
    labels={"year": "Year", "incidents": "Number of incidents", "partial_year": "Partial year?"},
    template="simple_white",
)
fig.update_xaxes(dtick=1)   # show every year on the x axis
fig.write_image(charts + "01_incidents_per_year.png", width=1000, height=500, scale=2)

# ---------------------------------------------------------------------------
# Chart 2: change from the year before (which years grew the most)
# ---------------------------------------------------------------------------
# leave out 2026 since it's a partial year (it would look like a big drop)
full_years = by_year[(by_year["partial_year"] == "no") & (by_year["year"] >= 2015)].copy()

# mark the 3 years with the biggest increase so they stand out
top_3_years = full_years.nlargest(3, "change")["year"]
full_years["top_3"] = full_years["year"].isin(top_3_years).map({True: "Top 3 increase", False: "Other years"})

fig = px.bar(
    full_years,
    x="year",
    y="change",
    text="change",
    color="top_3",
    color_discrete_map={"Top 3 increase": ORANGE, "Other years": GRAY},
    title="Change in reported incidents compared to the year before",
    labels={"year": "Year", "change": "Change in number of incidents", "top_3": ""},
    template="simple_white",
)
fig.update_xaxes(dtick=1)
fig.write_image(charts + "02_yoy_change.png", width=1000, height=500, scale=2)

# ---------------------------------------------------------------------------
# Chart 3: severity mix per year (each bar adds up to 100%)
# ---------------------------------------------------------------------------
severity = pd.read_csv(tables + "severity_by_year.csv")
severity["year"] = severity["year"].astype(str)   # text, because one of the "years" is "pre-2015"

fig = px.bar(
    severity,
    x="year",
    y="share_pct",
    color="severity",
    category_orders={"severity": ["CRITICAL", "HIGH", "MEDIUM", "LOW"]},
    # darker blue = more severe
    color_discrete_map={"LOW": "#86b6ef", "MEDIUM": "#5598e7", "HIGH": "#256abf", "CRITICAL": "#0d366b"},
    title="Severity of incidents by year (% of each year's incidents)",
    labels={"year": "Year", "share_pct": "% of incidents", "severity": "Severity"},
    template="simple_white",
)
fig.write_image(charts + "03_severity_mix.png", width=1000, height=500, scale=2)

# ---------------------------------------------------------------------------
# Chart 4: % of incidents rated HIGH or CRITICAL each year
# ---------------------------------------------------------------------------
serious_share = pd.read_csv(tables + "high_critical_share.csv")
serious_share = serious_share[serious_share["year"] != "pre-2015"]   # just the real years for a line chart
serious_share["year"] = serious_share["year"].astype(int)

fig = px.line(
    serious_share,
    x="year",
    y="share_pct",
    markers=True,
    text="share_pct",   # show the % next to each point
    title="% of incidents rated HIGH or CRITICAL",
    labels={"year": "Year", "share_pct": "% HIGH or CRITICAL"},
    template="simple_white",
)
fig.update_traces(line_color=BLUE, textposition="top center", texttemplate="%{y:.0f}%")
fig.update_xaxes(dtick=1)
fig.update_yaxes(range=[0, 100])
fig.write_image(charts + "04_high_critical_share.png", width=1000, height=500, scale=2)

print("Saved 4 charts to", charts)
