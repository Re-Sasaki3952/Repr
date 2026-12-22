"""Count LLM calls, test executions and tool calls per pipeline stage from the agent logs.

  python3 replication/cloud/scripts/stage_counts.py [out.csv]

Reads logs/agent/*.log and comparison_all274.csv of main_medium and sympy_all_medium, writes
one row per instance and prints the totals. The log prints one "... iteration N" line per LLM call.
"""
import csv, os, re, statistics as st, sys
from collections import Counter
from pathlib import Path

CLOUD = Path(__file__).resolve().parent.parent
out = sys.argv[1] if len(sys.argv) > 1 else CLOUD / 'main_medium/stage_counts_all274.csv'
LINE = re.compile(r'^\d{4}-\d\d-\d\d [\d:,]+ - \w+ - (.*)')
ITER = {'LLM-based bug localization iteration': 'bug_localization', 'Root cause analysis iteration': 'root_cause',
        'Test generation hints iteration': 'test_hints', 'Test case generation iteration': 'test_generation'}
TOOLS = ['ReadFile', 'Grep', 'Glob', 'SearchFilesSmart', 'FindRelatedEntities', 'InteractivePython', 'Bash']
LLM = ['bug_localization', 'root_cause', 'test_hints', 'test_generation', 'feedback_generation', 'review_llm']
COLS = LLM + ['llm_total', 'feedback_rounds', 'test_executions', 'review_rule_based', 'tool_total'] + ['tool_' + t for t in TOOLS + ['other']]


def count(path):
    c, feedback = Counter(), False
    with open(path, errors='replace') as f:
        for line in f:
            m = LINE.match(line)
            if not m:
                continue
            s = m[1]
            for prefix, stage in ITER.items():
                if s.startswith(prefix):
                    c['feedback_generation' if stage == 'test_generation' and feedback else stage] += 1
            if s.startswith('Continuing test case generation from existing conversation'):
                feedback = True; c['feedback_rounds'] += 1
            elif s.startswith('Code extraction successful, proceeding to execution'):
                c['test_executions'] += 1
            elif s.startswith('Starting execution review analysis'):
                c['review'] += 1
            elif s.startswith('Non-LLM analysis result'):
                c['review_rule_based'] += 1
            elif s.startswith('Executing tool: '):
                t = s[16:].split(' ')[0]
                c['tool_' + (t if t in TOOLS else 'other')] += 1; c['tool_total'] += 1
    c['review_llm'] = c['review'] - c['review_rule_based']
    c['llm_total'] = sum(c[k] for k in LLM)
    return c


resolved = {r['instance_id']: r['cloud_medium_resolved'] for r in csv.DictReader(open(CLOUD / 'main_medium/comparison_all274.csv'))}
logs = sorted(p for d in ('main_medium', 'sympy_all_medium') for p in (CLOUD / d / 'logs/agent').glob('*.log'))
rows = [(p.stem, count(p)) for p in logs]
assert {i for i, _ in rows} == set(resolved) and len(rows) == len(resolved)
with open(out, 'w', newline='') as f:
    w = csv.writer(f, lineterminator='\n')
    w.writerow(['instance_id', 'resolved'] + COLS)
    w.writerows([i, resolved[i]] + [c[k] for k in COLS] for i, c in rows)
print(f'{len(rows)} instances -> {os.path.relpath(out)}')
for k in COLS:
    v = [c[k] for _, c in rows]
    print(f'{k:26} total {sum(v):6}  mean {st.mean(v):6.2f}  median {st.median(v):5}  range {min(v)}-{max(v)}')
