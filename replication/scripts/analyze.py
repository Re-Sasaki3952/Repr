"""Per-instance analysis of official SWT-bench evaluation results for the sympy instances.

Run from the repository root:

  python replication/scripts/analyze.py MODEL_NAME --log-dir outputs --out medium.json
  python replication/scripts/analyze.py --compare none.json medium.json --csv summary.csv

The first form reads every run_instance_swt_logs/*/MODEL_NAME/*/report.json (the latest
report wins if an instance was evaluated more than once), counts feedback rounds in
LOG_DIR/batch_<instance_id>.log, classifies each instance and writes a JSON list.
The second form joins two such files into one CSV.

Categories (from tests_pred of the report):
  成功                      resolved (a test fails before the fix and passes after it)
  修正後も失敗              tests fail both before and after the fix (FAIL_TO_FAIL)
  修正前から成功(再現せず)  tests pass already before the fix (PASS_TO_PASS)
  修正後に失敗              tests pass before and fail after the fix (PASS_TO_FAIL)
  テスト結果なし            no test result (e.g. an exception or a missing package)
"""
import argparse
import csv
import glob
import json
import os
import re
import sys
import warnings
from collections import Counter

PAPER = "outputs_gpt_5_mini/ReProAgent.repro_agent_gpt_5_mini_lite.json"
FEEDBACK = "Continuing test case generation from existing conversation"
EXC = re.compile(r"^\s*([A-Za-z_][\w.]*(?:Error|Exception|Exit|Warning))\b:?\s*(.*)$")


def load_sympy_instances():
    warnings.simplefilter("ignore")
    sys.path.insert(0, os.getcwd())
    from src.swtbench.dataset import load_swebench_dataset

    ds = load_swebench_dataset(name="princeton-nlp/SWE-bench_Lite", filter_swt=True)
    return {d["instance_id"]: d for d in ds if d["repo"] == "sympy/sympy"}


def load_reports(model):
    reports = {}
    files = glob.glob(f"run_instance_swt_logs/*/{model}/*/report.json")
    for f in sorted(files, key=os.path.getmtime):
        run_dir = f.replace(os.sep, "/").split("/")[-4]
        for iid, rep in json.load(open(f)).items():
            reports[iid] = (rep, run_dir)
    return reports


def feedback_rounds(log_dir, iid):
    path = os.path.join(log_dir, f"batch_{iid}.log")
    if not os.path.exists(path):
        return None
    return open(path, "rb").read().count(FEEDBACK.encode())


def test_error(run_dir, model, iid, phase):
    """Summarize the exceptions in the test output before (pre) or after (post) the fix."""
    f = f"run_instance_swt_logs/{run_dir}/pred_{phase}__{model}/{iid}/test_output.txt"
    if not os.path.exists(f):
        return "(no output)"
    txt = open(f, errors="ignore").read()
    a = txt.find("test process starts")
    if a < 0:
        return "(tests did not run)"
    b = txt.find("tests finished", a)
    out, prev = [], ""
    for line in txt[a : b if b > 0 else len(txt)].splitlines():
        m = EXC.match(line)
        if m and not line.lstrip().startswith("File"):
            msg = m.group(1) + (": " + m.group(2) if m.group(2) else "")
            if m.group(1) == "AssertionError" and not m.group(2) and prev.strip().startswith("assert"):
                msg = "AssertionError: " + prev.strip()
            if msg[:110] not in out:
                out.append(msg[:110])
        if line.strip():
            prev = line
    end = txt[b : b + 90].splitlines()[0].strip(" =") if b > 0 else "(no summary line)"
    return " / ".join(out[:2]) + "  <" + end + ">"


def category(rep):
    if rep["resolved"]:
        return "成功"
    t = rep["tests_pred"]
    f2p, f2f, p2p, p2f = (len(t[k]) for k in ("FAIL_TO_PASS", "FAIL_TO_FAIL", "PASS_TO_PASS", "PASS_TO_FAIL"))
    if f2f and not f2p:
        return "修正後も失敗"
    if p2p and not (f2p or f2f):
        return "修正前から成功(再現せず)"
    if p2f:
        return "修正後に失敗"
    if not (f2p or f2f or p2p or p2f):
        return "テスト結果なし"
    return "その他"


def analyze(model, log_dir, out):
    data = load_sympy_instances()
    paper = set(json.load(open(PAPER))["resolved_ids"]) if os.path.exists(PAPER) else set()
    reports = load_reports(model)
    rows = []
    for iid in sorted(data, key=lambda s: int(s.split("-")[-1])):
        if iid not in reports:
            rows.append(dict(id=iid, ver=data[iid]["version"], paper=iid in paper, evaluated=False))
            continue
        rep, run_dir = reports[iid]
        t = rep["tests_pred"]
        row = dict(
            id=iid,
            ver=data[iid]["version"],
            paper=iid in paper,
            evaluated=True,
            run_id=run_dir,
            resolved=rep["resolved"],
            fb=feedback_rounds(log_dir, iid),
            cat=category(rep),
            **{k.lower(): len(t[k]) for k in ("FAIL_TO_PASS", "FAIL_TO_FAIL", "PASS_TO_PASS", "PASS_TO_FAIL")},
            coverage=rep.get("coverage_pred"),
            title=data[iid]["problem_statement"].strip().splitlines()[0][:90],
        )
        if not rep["resolved"]:
            row["err_pre"] = test_error(run_dir, model, iid, "pre")
            row["err_post"] = test_error(run_dir, model, iid, "post")
        rows.append(row)
    json.dump(rows, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    ev = [r for r in rows if r["evaluated"]]
    fbs = [r["fb"] for r in ev if r["fb"] is not None]
    print(f"{model}: evaluated {len(ev)}/{len(rows)}, resolved {sum(r['resolved'] for r in ev)}"
          f" (paper {len(paper & set(data))}/{len(rows)})")
    print("categories:", dict(Counter(r["cat"] for r in ev)))
    if fbs:
        bucket = lambda x: "0" if x == 0 else "1-2" if x <= 2 else "3-7" if x <= 7 else "8+"
        print(f"feedback rounds: total {sum(fbs)}, distribution {dict(Counter(bucket(x) for x in fbs))}")
    print("wrote", out)


def compare(a_path, b_path, out_csv):
    a = {r["id"]: r for r in json.load(open(a_path, encoding="utf-8"))}
    b = {r["id"]: r for r in json.load(open(b_path, encoding="utf-8"))}
    na, nb = (os.path.splitext(os.path.basename(p))[0] for p in (a_path, b_path))
    with open(out_csv, "w", newline="", encoding="utf-8-sig") as fh:
        w = csv.writer(fh)
        w.writerow(["instance_id", "version", "paper_resolved",
                    f"{na}_resolved", f"{na}_feedback", f"{na}_category",
                    f"{nb}_resolved", f"{nb}_feedback", f"{nb}_category", "issue_title"])
        for iid in sorted(b, key=lambda s: int(s.split("-")[-1])):
            ra, rb = a.get(iid, {}), b[iid]
            w.writerow([iid, rb["ver"], rb["paper"], ra.get("resolved"), ra.get("fb"), ra.get("cat"),
                        rb.get("resolved"), rb.get("fb"), rb.get("cat"), rb.get("title", ra.get("title"))])
    both = [i for i in b if a.get(i, {}).get("evaluated") and b[i].get("evaluated")]
    gained = [i for i in both if b[i]["resolved"] and not a[i]["resolved"]]
    lost = [i for i in both if a[i]["resolved"] and not b[i]["resolved"]]
    short = lambda ids: [i.split("-")[-1] for i in ids]
    print(f"{na} -> {nb}: gained {len(gained)} {short(gained)}, lost {len(lost)} {short(lost)}")
    print("wrote", out_csv)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("model", nargs="?", help="model_name_or_path used in the predictions")
    p.add_argument("--log-dir", default="outputs", help="directory with batch_<instance_id>.log")
    p.add_argument("--out", help="output JSON (default: <model>.per_instance.json)")
    p.add_argument("--compare", nargs=2, metavar=("A_JSON", "B_JSON"))
    p.add_argument("--csv", default="per_instance_summary.csv")
    args = p.parse_args()
    if args.compare:
        compare(*args.compare, args.csv)
    elif args.model:
        analyze(args.model, args.log_dir, args.out or f"{args.model}.per_instance.json")
    else:
        p.error("give MODEL_NAME or --compare")


if __name__ == "__main__":
    main()
