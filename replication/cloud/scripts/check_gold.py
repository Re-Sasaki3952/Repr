"""Check that the evaluation environment was usable: the gold tests must have run and gone from fail to pass.

  check_gold.py <run_id> <ids file>
"""
import json, os, sys
run, ids = sys.argv[1], open(sys.argv[2]).read().split()
os.chdir('/home/user/isenglab/reproagent/run_instance_swt_logs')
M = 'ReProAgent_gpt-5.4-mini-medium'
bad = 0
for i in ids:
    r = json.load(open(f'{run}/{M}/{i}/report.json'))[i]
    g, p = r.get('tests_gold') or {}, r.get('tests_pred') or {}
    n = lambda t: {k: len(v) for k, v in t.items() if v}
    notes = []
    if not g.get('FAIL_TO_PASS'): notes.append(f'gold has no F2P {n(g)}')
    if not n(p): notes.append('no generated test ran')
    for k in ('pred_pre', 'pred_post'):
        for l in open(f'{run}/{k}__{M}/{i}/test_output.txt', errors='replace'):
            if ': unbound variable' in l or 'No module named pytest' in l or ': command not found' in l:
                notes.append(f'{k}: {l.strip()[-120:]}'); break
    if notes: bad += 1; print(i, 'resolved' if r['resolved'] else 'unresolved', '|', '; '.join(notes))
print(f'{len(ids)} instances, {bad} to check')
