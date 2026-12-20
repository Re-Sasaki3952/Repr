#!/usr/bin/env bash
# Generate reproduction tests for the sympy instances of SWT-bench Lite one by one,
# and evaluate them with the official harness in chunks.
#
# Run from the repository root:
#   bash replication/scripts/run_sympy.sh [--effort medium|none|low|high] [--chunk 10]
#                                        [--prefix NAME] [--dry-run] [INSTANCE_ID ...]
#
# Results:
#   outputs/<instance_id>/, outputs/batch_<instance_id>.log   agent outputs and logs
#   outputs/<prefix>_c<N>.csv, outputs/preds_<prefix>_c<N>.jsonl   tests generated in chunk N
#   run_instance_swt_logs/<prefix>_c<N>/                      official evaluation logs
#   evaluation_results/<model>.<prefix>_c<N>.json             official evaluation summary
#
# Instances that already have outputs/<instance_id> are skipped, so the script can be
# re-run after an interruption. Use a new --prefix when resuming, so the chunk names
# (CSV files and run ids) of the earlier run are not reused.
set -u

EFFORT=medium
CHUNK=10
PREFIX=""
DRY_RUN=0
IDS_ARG=()
while [ $# -gt 0 ]; do
  case "$1" in
    --effort) EFFORT="$2"; shift 2 ;;
    --chunk) CHUNK="$2"; shift 2 ;;
    --prefix) PREFIX="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) IDS_ARG+=("$1"); shift ;;
  esac
done
PREFIX=${PREFIX:-sympy_${EFFORT}}
MODEL_NAME="ReProAgent_gpt-5.4-mini-${EFFORT}"
# Free space is checked here before each instance (Docker images need several GB).
DISK_PATH=${DISK_PATH:-/}
MIN_FREE_GB=${MIN_FREE_GB:-6}

if [ ! -f src/main.py ]; then echo "Run this from the repository root."; exit 1; fi
if [ -z "${OPENAI_API_KEY:-}" ] && [ "$DRY_RUN" -eq 0 ]; then echo "OPENAI_API_KEY is not set."; exit 1; fi
[ -f .venv/bin/activate ] && source .venv/bin/activate
export REPRO_REASONING_EFFORT="$EFFORT"
mkdir -p outputs

if [ ${#IDS_ARG[@]} -gt 0 ]; then
  ALL="${IDS_ARG[*]}"
else
  ALL=$(python - <<'PY'
import warnings
warnings.simplefilter("ignore")
from src.swtbench.dataset import load_swebench_dataset
ds = load_swebench_dataset(name="princeton-nlp/SWE-bench_Lite", filter_swt=True)
ids = sorted((d["instance_id"] for d in ds if d["repo"] == "sympy/sympy"), key=lambda s: int(s.split("-")[-1]))
print(" ".join(ids))
PY
)
fi
IDS=()
for id in $ALL; do [ -d "outputs/$id" ] || IDS+=("$id"); done

free_gb() { df -BG --output=avail "$DISK_PATH" | tail -1 | tr -dc '0-9'; }
clean_eval_images() {
  # Evaluation images are built per instance and are not reused; the env image is kept.
  local imgs
  imgs=$(docker images --format '{{.Repository}}:{{.Tag}}' | grep '^exec\.eval\.' || true)
  [ -n "$imgs" ] && docker rmi $imgs >/dev/null 2>&1
  docker container prune -f >/dev/null 2>&1
}
evaluate() {  # evaluate <csv> <run_id> <ids...>
  local csv=$1 run_id=$2; shift 2
  python -m src.utils.convert_csv_to_jsonl --csv "outputs/$csv" --output "outputs/preds_${run_id}.jsonl" \
    --model-name "$MODEL_NAME" >/dev/null 2>&1
  python -m src.swtbench.main --dataset_name princeton-nlp/SWE-bench_Lite --filter_swt \
    --predictions_path "outputs/preds_${run_id}.jsonl" --max_workers 1 \
    --instance_ids "$@" --run_id "$run_id" 2>&1 \
    | grep -aE 'Instances resolved|Instances unresolved|Instances with errors|Mean coverage:' | tr '\n' ' '
  echo
  clean_eval_images
}

echo "effort=$EFFORT model_name=$MODEL_NAME prefix=$PREFIX to run: ${#IDS[@]}  free: $(free_gb)GB"
if [ "$DRY_RUN" -eq 1 ]; then printf '%s\n' "${IDS[@]}"; exit 0; fi

stop=0; n=0
for ((s=0; s<${#IDS[@]}; s+=CHUNK)); do
  n=$((n+1)); RUN_ID="${PREFIX}_c${n}"; CSV="${RUN_ID}.csv"; done_ids=()
  echo "=== chunk $n start $(date '+%F %T')"
  for id in "${IDS[@]:s:CHUNK}"; do
    if [ "$(free_gb)" -lt "$MIN_FREE_GB" ]; then echo "STOP: free space below ${MIN_FREE_GB}GB before $id"; stop=1; break; fi
    t0=$(date +%s)
    python -m src.main --instance-ids "$id" --csv-filename "$CSV" > "outputs/batch_${id}.log" 2>&1
    code=$?
    res=$(grep -a 'transition:' "outputs/batch_${id}.log" | sed -E 's/.*transition: //' | tail -1)
    fb=$(grep -a -c "Continuing test case generation from existing conversation" "outputs/batch_${id}.log")
    clean_eval_images
    done_ids+=("$id")
    echo "--- $id exit=$code $(( ($(date +%s)-t0)/60 ))min feedback=$fb result=[${res:-none}]"
  done
  if [ ${#done_ids[@]} -gt 0 ] && [ -f "outputs/$CSV" ]; then
    evaluate "$CSV" "$RUN_ID" "${done_ids[@]}"
  fi
  echo "=== chunk $n end $(date '+%F %T')  free: $(free_gb)GB"
  [ $stop -eq 1 ] && break
done
echo "done: $(date '+%F %T')"
