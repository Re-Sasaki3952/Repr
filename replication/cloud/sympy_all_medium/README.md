# SWT-bench Lite sympy 全 71 件：クラウド実行（gpt-5.4-mini, reasoning medium）

- 実行: 2026-12-20、Claude Code クラウドコンテナ、3 並列、`REPRO_REASONING_EFFORT=medium`
- コード: `claude/cloud-run`（origin/main + Docker ビルド用 CA 注入 + filter_cases ファイル）
- 10 件（ids_sympy_compare.txt）は `../sympy_compare_medium` の生成結果を再利用し、残り 61 件を新規生成
- 評価: `src.swtbench.main --filter_swt`（run_id `sympy_all_eval`）、エラー 0 件

## 結果

| 設定 | 成功 (F2P) |
|---|---|
| 論文 gpt-5-mini | 45 / 71 |
| ローカル gpt-5.4-mini medium | 50 / 71 |
| **クラウド gpt-5.4-mini medium** | **54 / 71** |

Mean coverage 0.675 / Mean coverage delta 0.599

## ローカル medium との件ごとの比較（comparison.csv）

- 両方成功 47 / 両方失敗 14 / 一致 61 件（86%）
- ローカルのみ成功 (3): 13043, 14024, 24909
- クラウドのみ成功 (7): 13773, 15308, 15345, 18199, 19487, 20049, 20322
- どちらかで成功: 57 / 71
- 両方失敗 (14): 12171, 12236, 14308, 15678, 16106, 16281, 16503, 17022, 17630, 17655, 19254, 21171, 21379, 23191

生成は LLM のサンプリングに依存するため、同じ設定でも件ごとの成否は揺れる。差の大部分は実行ごとのばらつきと考えられる。

## ファイル

- `comparison.csv`: 件ごとの論文 / ローカル / クラウドの成否とフィードバック回数
- `sympy_all_eval.csv`, `preds_sympy_all_eval.jsonl`: 生成テスト
- `ReProAgent_gpt-5.4-mini-medium.sympy_all_eval.json`: 評価サマリ
- `reports/`: 件ごとの評価レポート
- `progress/`: ワーカーごとの CSV とログ
- `logs/agent/<id>.log`: 各インスタンスのエージェント実行ログ（バグ特定・原因分析・テスト生成・フィードバック）
- `logs/worker*.log`, `logs/all.log`: ワーカーごとの開始・終了時刻、終了コード、フィードバック回数
- `logs/eval_sympy_all.log`: 評価コマンドの出力
- `logs/eval/<条件>/<id>/`: 評価時のテストスクリプト（eval.sh）、実行ログ、テスト出力（pred_pre = 修正前、pred_post = 修正後）
