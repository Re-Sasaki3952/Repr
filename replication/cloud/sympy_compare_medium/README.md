# クラウド環境とローカル環境の比較（sympy 10件, gpt-5.4-mini, reasoning medium）

クラウド（Claude Code のクラウドコンテナ）で、ローカルと同じコード・設定で動くかを確かめるために、
ローカルの medium で成功した 50 件から番号順に 5 件おきに選んだ 10 件を実行した結果です。

| インスタンス | クラウド | ローカル | 修正回数（クラウド / ローカル） |
|---|---|---|---|
| sympy__sympy-11400 | 成功 | 成功 | 0 / 0 |
| sympy__sympy-13437 | 成功 | 成功 | 0 / 0 |
| sympy__sympy-13971 | 成功 | 成功 | 0 / 0 |
| sympy__sympy-14817 | 成功 | 成功 | 0 / 0 |
| sympy__sympy-16988 | 成功 | 成功 | 0 / 0 |
| sympy__sympy-18532 | 成功 | 成功 | 0 / 0 |
| sympy__sympy-20154 | 成功 | 成功 | 0 / 0 |
| sympy__sympy-21055 | 成功 | 成功 | 0 / 0 |
| sympy__sympy-22005 | 成功 | 成功 | 0 / 1 |
| sympy__sympy-24066 | 成功 | 成功 | 0 / 0 |

- 成功 = 公式評価で FAIL_TO_PASS のテストがあること（10件とも F2P 1件、F2F/P2F 0件）。
- 実行設定：`REPRO_REASONING_EFFORT=medium`、3並列（`scripts/run_parallel.sh`）、評価は `scripts/evaluate.sh`（`src.swtbench.main`）。
- クラウドだけの設定：Docker イメージ作成時にプロキシの CA 証明書を入れる（`EXTRA_CA_BUNDLE`）、MCP サーバー取得用の `NODE_EXTRA_CA_CERTS`。
- 対象はローカルで成功した件だけなので、成功率の比較ではなく「クラウドでも同じように動くか」の確認です。
