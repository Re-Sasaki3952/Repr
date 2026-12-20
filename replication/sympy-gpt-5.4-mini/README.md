# ReProAgent 追試結果（SWT-bench Lite / sympy 71件, gpt-5.4-mini）

ReProAgent（バグ再現テスト生成）を SWT-bench Lite の sympy 71件で追試した結果です。
論文のバックボーン gpt-5-mini は提供終了のため、gpt-5.4-mini（OpenAI Responses API）で実行しました。
評価は本リポジトリの公式評価スクリプト（`src.swtbench.main`、grading は論文と同一）で行っています。
再現手順と実行・集計スクリプトは [`../REPRODUCE.md`](../REPRODUCE.md) を参照してください。

## 結果

| 設定 | 成功 (F→P) | 成功率 | 修正回数の合計 | 修正0回 | 修正8回以上 |
|---|---|---|---|---|---|
| 論文 (gpt-5-mini) | 45 / 71 | 63.4% | — | — | — |
| gpt-5.4-mini, reasoning なし | 35 / 71 | 49.3% | 334 | 32 | 17 |
| gpt-5.4-mini, reasoning medium | **50 / 71** | **70.4%** | **39** | **57** | **2** |

- medium では修正回数の上限（19回）に達した件はなく、最大は 21612 の10回。
- 推論なし → medium で新たに成功 18件、成功から失敗に変わった件 3件（13773, 15678, 21171）。
- 論文との比較（medium）：両方成功 40件 / こちらだけ成功 10件 / 論文だけ成功 5件（12236, 13773, 18199, 20322, 23191）。

## 失敗要因の内訳

| 要因 | 推論なし | medium |
|---|---|---|
| 期待値の誤り（修正後も失敗）：表示形式 | 10 | 9 |
| 期待値の誤り（修正後も失敗）：計算結果 | 13 | 7 |
| 環境・例外（テスト結果なし） | 7 | 5 |
| 再現できず（修正前から成功） | 4 | 0 |
| 期待値が逆（修正後に失敗） | 2 | 0 |
| **計** | **36** | **21** |

medium で新たに成功した18件の内訳（推論なしでの失敗要因）：期待値の誤り 11、環境・例外 4、再現できず 3。

## 実行設定

- モデル：`gpt-5.4-mini`、Responses API（`store=False`）、`reasoning_effort` = none / medium
- コード側の変更（本リポジトリに反映済み）：
  - `src/config.py`：モデルを `gpt-5.4-mini` に変更、`reasoning_effort` は既定 `"medium"`（環境変数 `REPRO_REASONING_EFFORT` で変更可。推論なしの実行では `"none"`）、Responses API 使用、`store=False`
  - `src/stream_handler.py`：Responses API が返すリスト形式の content をテキストに変換
  - `src/main.py`：ローカルのリポジトリパス（`/root/zy`）を環境変数 `REPRO_LOCAL_REPO_DIR` で指定する形にし、未指定時は GitHub から clone
  - `pyproject.toml` / `uv.lock`：tree-sitter 0.21.3、grep-ast < 0.4 に固定、gitpython と ruamel-yaml を追加
  - 評価（`src/swtbench/`、grading）は変更していない
- 実行環境：WSL2 Ubuntu 24.04 + Docker、1件ずつ逐次実行
- medium の最初の5件（11400 を除く 12481, 13031, 14774, 18199, 23191）は「論文のみ成功」から選んで先行実行したもの。最終的に71件すべてを評価しているため、全体の成功率にはこの選び方の偏りは影響しない。

## ファイル構成

| パス | 内容 |
|---|---|
| `per_instance_summary.csv` | 71件ごとの論文 / 推論なし / medium の成否・修正回数・失敗要因 |
| `none/`, `medium/` | 各設定の結果 |
| `*/per_instance.json` | 件ごとの詳細（F2P/F2F/P2P/P2F 件数、失敗時のテスト出力の要約など） |
| `*/evaluation_results/` | 公式評価の集計 JSON（実行バッチごと） |
| `*/predictions/` | 評価に投入した予測（生成テストの diff, jsonl） |
| `*/csv/` | エージェントが出力した CSV（生成テストと実行結果） |

`category` の値：`成功` / `修正後も失敗` / `テスト結果なし` / `修正前から成功(再現せず)` / `修正後に失敗`。
`fb` / `*_feedback` はフィードバックによるテスト修正の回数。
