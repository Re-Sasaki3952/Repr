"""List evaluated instances where one of the six test outputs is missing, empty or shows a disk/timeout problem.

make_run_report only checks pred_pre, so an instance whose later runs were cut off is counted as unresolved.
  check_outputs.py <run_id> <ids file>
"""
import glob, os, re, sys
run, ids = sys.argv[1], open(sys.argv[2]).read().split()
os.chdir('/home/user/isenglab/reproagent/run_instance_swt_logs')
M = 'ReProAgent_gpt-5.4-mini-medium'
bad = 0
for i in ids:
    pred = {p: glob.glob(f'{run}/{p}__{M}/{i}') for p in ('pred_pre', 'pred_post')}
    rest = {p: glob.glob(f'{p}/{i}/*') for p in ('gold_pre', 'gold_post', 'base_pre', 'base_post')}
    notes = []
    for p, dirs in {**pred, **rest}.items():
        if not dirs: notes.append(f'{p}: no directory')
        for d in dirs:
            f = d + '/test_output.txt'
            if not os.path.exists(f): notes.append(f'{p}: no output'); continue
            s = open(f, errors='replace').read()
            if not s.strip(): notes.append(f'{p}: empty')
            m = re.search(r'No space left on device|Timeout error: \d+ seconds|Killed', s)
            if m: notes.append(f'{p}: {m.group(0)}')
    if notes: bad += 1; print(i, '; '.join(notes))
print(f'{len(ids)} instances, {bad} to check')
