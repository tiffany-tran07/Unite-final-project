# Subquestion 1: How have AI incidents evolved over time?

**Data:** `cleaned.csv` (5,691 records). We analysed only the 1,900 records with `recordType = INCIDENT`. The research, commentary and vulnerability records are not real-world incidents, and most of them were collected in 2026, which would create a false spike in that year. Each incident's year comes from `dateOccurred`. The data ends on 31 Oct 2026, so 2026 is a partial year. All tables are produced by [ai_evolution_analysis.sh](ai_evolution_analysis.sh) (`sh` + `awk`), the significance tests by [ai_evolution_stats.py](ai_evolution_stats.py) (`statsmodels`), and the charts by [ai_evolution_charts.py](ai_evolution_charts.py) (Plotly Express).

---

## 1. How has the number of reported AI incidents changed annually, and which years had the largest increases?

**Method**
- Counted incidents per year of `dateOccurred` with `awk`, then calculated each year's change from the year before (number and %).
- Because 2026 only runs to October, also compared every year over the same January–October window and left 2026 out of the year-over-year comparison.

**Finding**

Reported incidents stayed under 60 per year until 2019. They roughly doubled in 2020, then grew sharply, more than quadrupling from **111 in 2022 to 470 in 2025**. The three largest increases came in consecutive years, **2025 (+153)**, **2024 (+137)** and **2023 (+69)**, which points to sustained acceleration rather than a one-off jump. The largest *percentage* increase was 2020 (+111%), but from a small base (45 → 95).

The 2026 total (391) looks like a drop, but it covers only ten months. Over the same January–October window, 2026 (391) and 2025 (395) are nearly equal, so growth appears to have **levelled off at about 40 incidents per month**.

![Incidents per year](01_incidents_per_year.png)
![Year-over-year change](02_yoy_change.png)

---

## 2. How has the distribution of incident severity changed over time?

**Method**
- For each year, calculated the percentage of incidents rated CRITICAL, HIGH, MEDIUM or LOW, plus the combined HIGH+CRITICAL ("serious") share. Years before 2015 were grouped together because each had fewer than 15 incidents.
- Counted which categories the serious incidents from 2022 onward belong to.
- Used a two-proportion z-test (`statsmodels`, in [ai_evolution_stats.py](ai_evolution_stats.py)) to check whether the changes are statistically significant.

**Finding**

Before 2022 the serious share moved around between 25% and 49%, but those years have few incidents. From 2022 the shift is clear: the share of incidents rated HIGH or CRITICAL **doubled from 27% in 2022 to 54% in 2025** (z = 5.2, p < 0.001). The change happened mainly between MEDIUM and HIGH. MEDIUM went from 71% to 45% of incidents while HIGH went from 24% to 51%. CRITICAL stayed rare every year, at 2–4%, and LOW almost never appears.

In 2026 the serious share **fell back to 39%** (z = −4.5, p < 0.001), with MEDIUM rising again to 56%. Deepfakes are the largest single contributor, making up about half (51%) of all serious incidents since 2022, followed by LLM incidents (22%). The serious incidents also come from privacy, surveillance, bias, agent and autonomous-system cases.

![Severity mix](03_severity_mix.png)
![High or critical share](04_high_critical_share.png)

---

## Potential sources of bias

**Our results are only as good as the dataset.** These are *reported* incidents collected by one source: 98.6% come from the AI Incident Database. Many real incidents are never reported, never covered by the media, or never added to the database, especially outside English-language and US news. Rising counts may therefore reflect more media attention and curation effort (particularly after ChatGPT's release in late 2022) as much as more real-world harm.

Two further issues affect the most recent years. First, severity was assigned by an AI model (Qwen) rather than human experts, so shifts such as the 2026 drop may partly reflect how the model labelled newer records. Second, some incidents are only reported months or years after they happen. As a result, 2025 and especially 2026 are probably undercounted, and the apparent plateau may partly be an artifact of reporting delay.
