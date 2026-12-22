"""Compare an evaluation run with the paper's released SWT-bench Lite results.

  compare_paper.py <ids file> <eval json> [<ids file> <eval json> ...] [--csv out.csv]

Prints per-repo counts, paired agreement on the instances the paper evaluated (267 of 274),
and writes one row per instance. The seven instances missing from the released results are
reported separately because the paper's Table 4 does not count them.
"""
import csv, json, os, sys
from collections import Counter
from math import comb

REPO = os.environ.get('REPO', '/home/user/isenglab/reproagent')
args = sys.argv[1:]
out = None
if '--csv' in args:
    i = args.index('--csv'); out = args[i + 1]; del args[i:i + 2]

paper = json.load(open(f'{REPO}/outputs_gpt_5_mini/ReProAgent.repro_agent_gpt_5_mini_lite.json'))
p_ok, p_all = set(paper['resolved_ids']), set(paper['resolved_ids']) | set(paper['unresolved_ids'])

ids, ok, err = [], set(), set()
for f, j in zip(args[::2], args[1::2]):
    these = open(f).read().split()
    e = json.load(open(j))
    res, unres, bad = set(e['resolved_ids']), set(e['unresolved_ids']), set(e['error_ids'])
    assert set(these) == res | unres | bad, f'{j}: ids do not match {f}'
    ids += these; ok |= res; err |= bad
assert len(ids) == len(set(ids))

repo = lambda i: i.split('__')[0]
common = [i for i in ids if i in p_all]
extra = [i for i in ids if i not in p_all]
rate = lambda a, b: f'{a}/{b} ({100 * a / b:.1f}%)' if b else '-'

print(f'instances {len(ids)}, errors {len(err)}, also in paper {len(common)}, only here {len(extra)}')
print(f'\n| repo | paper | this run | this run, all |\n|---|---|---|---|')
for r in sorted(set(map(repo, ids)), key=lambda r: -sum(repo(i) == r for i in ids)):
    c, a = [i for i in common if repo(i) == r], [i for i in ids if repo(i) == r]
    print(f'| {r} | {rate(sum(i in p_ok for i in c), len(c))} | {rate(sum(i in ok for i in c), len(c))} | {rate(sum(i in ok for i in a), len(a))} |')
print(f'| total | {rate(sum(i in p_ok for i in common), len(common))} | {rate(sum(i in ok for i in common), len(common))} | {rate(sum(i in ok for i in ids), len(ids))} |')

k = Counter((i in p_ok, i in ok) for i in common)
b, c = k[True, False], k[False, True]
n = b + c
p = min(1.0, 2 * sum(comb(n, x) for x in range(min(b, c) + 1)) / 2 ** n) if n else 1.0
print(f'\nboth {k[True, True]}, neither {k[False, False]}, paper only {b}, this run only {c}; exact McNemar p = {p:.3f}')
print('not in paper:', {i: i in ok for i in extra})

if out:
    with open(out, 'w', newline='') as f:
        w = csv.writer(f)
        w.writerow(['instance_id', 'paper_resolved', 'cloud_medium_resolved', 'agree'])
        for i in ids:
            pr = (i in p_ok) if i in p_all else ''
            w.writerow([i, pr, i in ok, '' if pr == '' else pr == (i in ok)])
    print('wrote', out)
