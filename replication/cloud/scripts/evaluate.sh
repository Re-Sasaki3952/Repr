#!/usr/bin/env bash
# Evaluate generated tests with the official SWT-bench harness.
#
#   evaluate.sh <tag> <run_id> [instance_id ...]
#
# Merges outputs/<tag>_w*.csv, converts them to a predictions jsonl and runs
# src.swtbench.main for the given instances (all instances in the CSVs if none given).
set -u
TAG=$1; RUN_ID=$2; shift 2
REPO=${REPO:-/home/user/isenglab/reproagent}
MODEL_NAME=${MODEL_NAME:-ReProAgent_gpt-5.4-mini-medium}
EVAL_WORKERS=${EVAL_WORKERS:-2}
export MPL_DOWNLOAD_CACHE=${MPL_DOWNLOAD_CACHE:-/home/user/runner2/mpl-cache}   # freetype tarball for matplotlib builds (sha256-named)
export EXTRA_CA_BUNDLE=${EXTRA_CA_BUNDLE:-/root/.ccr/ca-bundle.crt}
export OPENAI_API_KEY=${OPENAI_API_KEY:-sk-dummy}
export HF_HUB_DISABLE_XET=1
export REPRO_COMPAT_ENVS=${REPRO_COMPAT_ENVS:-047fc5e6316acbe3027f27,fc8235bb41fea90b41065e}   # sklearn/pylint envs hit qt-main / pip>=25.3 drift
cd "$REPO" || exit 1

merged=outputs/${RUN_ID}.csv
python3 - "$merged" outputs/${TAG}_w*.csv <<'PY'
import csv, sys
out, srcs = sys.argv[1], sys.argv[2:]
rows, header = [], None
for s in srcs:
    with open(s, newline="", encoding="utf-8") as f:
        r = csv.DictReader(f)
        header = header or r.fieldnames
        rows += list(r)
with open(out, "w", newline="", encoding="utf-8") as f:
    w = csv.DictWriter(f, fieldnames=header)
    w.writeheader()
    w.writerows(rows)
print(f"merged {len(rows)} rows from {len(srcs)} files -> {out}")
PY

if [ $# -eq 0 ]; then
  set -- $(python3 -c "import csv,sys; print(' '.join(sorted({r['instance_id'] for r in csv.DictReader(open(sys.argv[1], encoding='utf-8'))})))" "$merged")
fi

uv run python -m src.utils.convert_csv_to_jsonl --csv "$merged" \
  --output "outputs/preds_${RUN_ID}.jsonl" --model-name "$MODEL_NAME"
uv run python -m src.swtbench.main --dataset_name princeton-nlp/SWE-bench_Lite --filter_swt \
  --predictions_path "outputs/preds_${RUN_ID}.jsonl" --max_workers "$EVAL_WORKERS" \
  --instance_ids "$@" --run_id "$RUN_ID" 2>&1 \
  | grep -aE 'Instances resolved|Instances unresolved|Instances with errors|Mean coverage'
