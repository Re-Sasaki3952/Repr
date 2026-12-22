"""Per-repo evaluation progress and the last error of instances without results."""
import os, re
from collections import Counter
os.chdir('/home/user/isenglab/reproagent/run_instance_swt_logs')
ids = open('/home/user/runner2/ids_main.txt').read().split()
b = 'main_eval/pred_%s__ReProAgent_gpt-5.4-mini-medium/%s/'
ok = lambda i: all(os.path.exists(b % (p, i) + 'test_output.txt') for p in ('pre', 'post'))
r = lambda i: i.split('__')[0]
t, d = Counter(map(r, ids)), Counter(r(i) for i in ids if ok(i))
print(sum(d.values()), '/', len(ids), {k: f"{d[k]}/{t[k]}" for k in t})
for i in ids:
    if ok(i): continue
    for p in ('pre', 'post'):
        f = b % (p, i) + 'run_instance.log'
        if os.path.exists(f):
            m = re.findall(r'^\S+ (\S+?),\d+ - ERROR - (.*)', open(f, errors='replace').read(), re.M)
            print(' ', p, i, m[-1][0] + ' ' + m[-1][1][:110] + ' ... ' + m[-1][1][-60:] if m else 'running')
