# SWT-bench Lite 本番：sympy 以外の 203 件と、274 件全体のまとめ（gpt-5.4-mini, reasoning medium）

- 実行: 2026-12-21〜22、Claude Code クラウドコンテナ、3 並列、`REPRO_REASONING_EFFORT=medium`
- 評価: `src.swtbench.main --filter_swt`（run_id `main_eval`）、エラー 0 件
- sympy 71 件は `../sympy_all_medium` の結果をそのまま使用

## 結果（論文と同じ 267 件）

論文の表 4 と公開結果は 267 件で、Lite の 274 件のうち 7 件（sklearn 4、pylint 3）を含まない。
主な比較はこの 267 件で行う。右端は 7 件を加えた全件。

| リポジトリ | 論文 gpt-5-mini | 今回 gpt-5.4-mini medium | 今回・全 274 件 |
|---|---|---|---|
| django | 73/113 (64.6%) | 84/113 (74.3%) | 84/113 |
| sympy | 45/71 (63.4%) | 54/71 (76.1%) | 54/71 |
| scikit-learn | 13/19 (68.4%) | 14/19 (73.7%) | 17/23 |
| matplotlib | 11/23 (47.8%) | 14/23 (60.9%) | 14/23 |
| sphinx | 2/11 (18.2%) | 2/11 (18.2%) | 2/11 |
| pytest | 3/11 (27.3%) | 8/11 (72.7%) | 8/11 |
| pylint | 1/3 (33.3%) | 1/3 (33.3%) | 1/6 |
| xarray | 2/5 (40.0%) | 2/5 (40.0%) | 2/5 |
| astropy | 3/4 (75.0%) | 4/4 (100.0%) | 4/4 |
| seaborn | 2/4 (50.0%) | 3/4 (75.0%) | 3/4 |
| flask | 0/2 (0.0%) | 0/2 (0.0%) | 0/2 |
| requests | 1/1 (100.0%) | 0/1 (0.0%) | 0/1 |
| **合計** | **156/267 (58.4%)** | **186/267 (69.7%)** | **189/274 (69.0%)** |

- 件ごと（267 件）: 両方成功 142 / 今回のみ 44 / 論文のみ 14 / 両方失敗 67（McNemar 正確検定 p = 0.0001）
- sympy 以外の 196 件: 論文 111 (56.6%)、今回 132 (67.3%)
- sympy 以外の 203 件: 今回 135 (66.5%)、Mean coverage 0.758 / delta 0.695
- 274 件全体: Mean coverage 0.736 / delta 0.670（論文の公開結果は 267 件で 0.774 / 0.652）

## 読むときの注意

元の ReProAgent からの修正は [MODIFICATIONS.md](../../MODIFICATIONS.md) にまとめている。

- **モデルが論文と違う。** gpt-5-mini は提供終了のため gpt-5.4-mini を使用。
- **環境を作った時期が論文と違う。** 版が固定されていない依存パッケージは新しくなっている。差のすべてがモデルによるとは言えない。
- **各件 1 回の生成。** LLM のサンプリングによる揺れがある。

### 環境を修正した 7 件（論文の 267 件には含まれない）

sklearn 25500 / 25570 / 25638 / 25747 と pylint 7114 / 7228 / 7993 は、そのままではイメージを作れない。
`REPRO_COMPAT_ENVS` で指定した環境だけに、`src/swtbench/docker_build.py` の `_inject_compat_fixes` が次を適用する。

- `pip<25.3`（古い方式の開発用インストールが廃止されたため）
- `QT_XCB_GL_INTEGRATION=none`（conda の qt-main の有効化処理が未定義変数で止まるため）
- sklearn のみ `setuptools<80`（テストのたびに全体を再コンパイルし、生成時の 300 秒の制限を超えるため）

### sklearn 4 件のやり直し

sklearn の 4 件は、最初の本番では上の修正が不十分で、生成でも評価でもテストが一度も動いていなかった（結果は 4 件とも失敗と出ていた）。
成否ではなく環境の不具合を理由に、この 4 件だけ生成からやり直した。

1. 最初の本番: 変数を空にしていたため、2 回目の conda 有効化で停止
2. 1 回目のやり直し: 毎回の再コンパイルで時間切れになり、途中で中止
3. 2 回目のやり直し: 正解テストが 4 件とも「修正前は失敗、修正後は成功」になることを確認してから生成。これを採用（3/4 成功）

`logs/worker*.log` には 1〜3 のすべての開始記録が残っている。

### 正解テストが F2P にならない 9 件（`gold_f2p` = 0）

- sphinx 8435 / 8474 / 8506 / 8595 / 8721 / 8801、pylint 6506 / 7080: 依存パッケージの更新などで、この環境では正解テストも通らない。論文でも 8 件すべて失敗しており、手を加えていない。
- matplotlib 23299: 正解テストのファイルが新しい pytest で読み込めない。生成テストは F2P になり、成功と判定された。

## 工程ごとの実行回数（全 274 件、`stage_counts_all274.csv`）

「回数」は LLM の呼び出し回数。テスト実行と作り直しだけは、その回数。

| 工程 | 列名 | 合計 | 平均 | 中央値 | 範囲 |
|---|---|---|---|---|---|
| バグ箇所の特定 | `bug_localization` | 2,963 | 10.8 | 10 | 3〜28 |
| 根本原因の分析 | `root_cause` | 1,579 | 5.8 | 5 | 2〜26 |
| テスト方針の作成 | `test_hints` | 1,348 | 4.9 | 4 | 1〜25 |
| テスト生成（初回） | `test_generation` | 1,999 | 7.3 | 6 | 1〜40 |
| フィードバックによる修正 | `feedback_generation` | 1,531 | 5.6 | 0 | 0〜165 |
| 実行結果の判定（LLM） | `review_llm` | 491 | 1.8 | 1 | 0〜19 |
| **LLM 呼び出しの合計** | `llm_total` | **9,911** | **36.2** | 30 | 12〜249 |
| 作り直しの回数（上限 19） | `feedback_rounds` | 495 | 1.8 | 0 | 0〜19 |
| テストの実行 | `test_executions` | 769 | 2.8 | 1 | 1〜20 |
| LLM を使わない判定 | `review_rule_based` | 278 | 1.0 | 0 | 0〜20 |
| ツールの使用 | `tool_total`（内訳は `tool_*`） | 15,518 | 56.6 | 48.5 | 12〜262 |

- 作り直し 0 回が 165 件。上限の 19 回に達したのは 12 件（sphinx 8、django 3、sympy 1）
- SequentialThinking ツールは一度も呼び出されていない（`tool_other` = 0）
- sklearn のやり直した 4 件は、採用した最後の実行だけを数えている
- 再集計: `python3 replication/cloud/scripts/stage_counts.py`

## ファイル

- `comparison.csv`: 203 件の論文 / クラウドの成否、フィードバック回数、正解テストの F2P 数
- `comparison_all274.csv`: sympy を含む 274 件の同じ表（`paper_resolved` が空の 7 件は論文の集計対象外）
- `stage_counts_all274.csv`: 274 件の工程ごとの実行回数
- `main_eval.csv`, `preds_main_eval.jsonl`: 生成テスト
- `ReProAgent_gpt-5.4-mini-medium.main_eval.json`: 評価サマリ
- `reports/`: 件ごとの評価レポート
- `progress/`: ワーカーごとの生成結果 CSV
- `logs/agent/<id>.log`: 各インスタンスのエージェント実行ログ
- `logs/worker*.log`, `logs/all.log`: 開始・終了時刻、終了コード、フィードバック回数
- `logs/eval_main*.log`: 評価コマンドの出力（`eval_main_final.log` が最終）
- `logs/eval/<条件>/<id>/`: 評価時の eval.sh、実行ログ、テスト出力（pred_pre = 修正前、pred_post = 修正後）

集計は次で再現できる（`<...>` は ID 一覧と評価サマリ）。

    python3 replication/cloud/scripts/compare_paper.py <ids_main.txt> <main_eval.json> <ids_sympy_all.txt> <sympy_all_eval.json>
