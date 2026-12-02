#!/usr/bin/env bash
# Run from anywhere; install requirements.txt into .venv first.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
mkdir -p logs
exec > >(tee logs/run.log) 2>&1
trap 'echo "ERROR: workflow failed at line $LINENO (exit $?)" >&2' ERR
export PATH="$PWD/.venv/bin:$PATH"
echo "Workflow started: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
[[ -r incidents.csv && -s incidents.csv ]] || { echo 'ERROR: incidents.csv is missing, unreadable or empty.' >&2; exit 1; }
command -v python3 >/dev/null || { echo 'ERROR: Python 3 is required.' >&2; exit 1; }
python3 -c 'import pandas, statsmodels, plotly.express, kaleido' || { echo 'ERROR: Install Python dependencies from requirements.txt (see README.txt).' >&2; exit 1; }
bash analyze.sh incidents.csv
sh ai_evolution/ai_evolution_analysis.sh
python3 ai_evolution/ai_evolution_stats.py
python3 ai_evolution/ai_evolution_charts.py
bash ai_category_analysis/ai_category_analysis.sh cleaned.csv
bash societal_impact/analyze_impact.sh cleaned.csv
echo "Workflow completed: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
