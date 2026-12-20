# 追試の再現手順（SWT-bench Lite / sympy, gpt-5.4-mini）

`replication/sympy-gpt-5.4-mini/` の結果を出したときの手順です。
結果の概要はそちらの README を参照してください。

## 1. 実行環境

追試で使った環境：

| 項目 | 内容 |
|---|---|
| OS | Windows 11 + WSL2 Ubuntu 24.04（Linux ならそのままで可） |
| Python | 3.12（uv が作る `.venv`） |
| Docker | WSL 内の Docker Engine（`sudo` なしで `docker` が使えるようにしておく） |
| ディスク | 空き 20GB 以上を推奨。テスト実行用の Docker イメージを件ごとに作り、評価後に削除する |
| ネットワーク | OpenAI API と Hugging Face（データセットの取得）に接続できること |

## 2. セットアップ

```bash
git clone https://github.com/Re-Sasaki3952/Repr.git
cd Repr
uv sync            # pyproject.toml / uv.lock の依存を .venv に入れる
source .venv/bin/activate
```

API キーはリポジトリに置かず、環境変数で渡します。例えば `~/.openai_env` に

```bash
export OPENAI_API_KEY="（自分のキー）"
```

と書いて、実行前に `source ~/.openai_env` します。

### モデルと推論モード

`src/config.py` は `gpt-5.4-mini` を Responses API（`store=False`）で使う設定です。
推論モード（`reasoning_effort`）は環境変数 `REPRO_REASONING_EFFORT` で切り替えられ、未設定なら `medium` です。
下の実行スクリプトは `--effort` の値をこの環境変数に渡します。

## 3. 実行（生成 → 公式評価）

リポジトリのルートで：

```bash
source ~/.openai_env
# 推論 medium で sympy 全71件
bash replication/scripts/run_sympy.sh --effort medium
# 推論なし
bash replication/scripts/run_sympy.sh --effort none
# 件を指定する場合
bash replication/scripts/run_sympy.sh --effort medium sympy__sympy-24152 sympy__sympy-11400
# 実行せずに対象の件だけ表示
bash replication/scripts/run_sympy.sh --effort medium --dry-run
```

- 1件ずつ `python -m src.main` で生成し、10件ごと（`--chunk`）に公式評価（`src.swtbench.main`）にかけます。
- 予測のモデル名は `ReProAgent_gpt-5.4-mini-<effort>` です。
  （公開済みの推論なしの結果は `ReProAgent_gpt-5.4-mini` という名前で評価しています。）
- 出力先：
  - `outputs/<instance_id>/`, `outputs/batch_<instance_id>.log`：エージェントの出力とログ
  - `outputs/<prefix>_c<N>.csv`, `outputs/preds_<prefix>_c<N>.jsonl`：生成したテスト
  - `run_instance_swt_logs/<prefix>_c<N>/`：公式評価のログ（`report.json` など）
  - `evaluation_results/<モデル名>.<prefix>_c<N>.json`：評価の集計
- `outputs/` は推論モードで共通です。none と medium の両方を回すときは、1つ目が終わったら
  `mv outputs outputs_none` のように退避してから2つ目を始めてください（`outputs/<id>` がある件は飛ばされるため）。
- 所要時間の目安（medium）：1件あたり平均約10分（評価を含む）、71件で11〜12時間。

### 中断と再開

- `outputs/<instance_id>` がある件は飛ばすので、同じコマンドを再実行すれば続きから再開できます。
- 再開するときは `--prefix sympy_medium_2` のように前回と別の名前を付けてください。前回の CSV と評価の run_id を上書きしないためです。
- 実行中にネットワークが切れると、その件で止まったままになります。Ctrl-C で止め、途中だった件の
  `outputs/<instance_id>/` と `outputs/batch_<instance_id>.log` を削除してから再開してください。
- ディスクの空きが `MIN_FREE_GB`（既定 6GB）を下回ると止まります。調べる場所は `DISK_PATH`（既定 `/`）です。
  WSL で Docker のデータが C ドライブにある場合は `DISK_PATH=/mnt/c` を指定します。

## 4. 集計

```bash
# 件ごとの成否・修正回数・失敗要因（JSON）
python replication/scripts/analyze.py ReProAgent_gpt-5.4-mini-medium --log-dir outputs --out medium.json
python replication/scripts/analyze.py ReProAgent_gpt-5.4-mini --log-dir outputs_none --out none.json
# 2つを並べた CSV（論文の成否も含む）
python replication/scripts/analyze.py --compare none.json medium.json --csv per_instance_summary.csv
```

- 評価結果は `run_instance_swt_logs/*/<モデル名>/*/report.json` から読みます。同じ件を複数回評価した場合は新しいほうを使います。
- 修正回数は、ログ中の `Continuing test case generation from existing conversation` の回数です。
- 論文の成否は `outputs_gpt_5_mini/ReProAgent.repro_agent_gpt_5_mini_lite.json` から読みます。
- 失敗要因の分類：

| 分類 | 意味 |
|---|---|
| 成功 | 修正前に失敗し、修正後に成功するテストがある |
| 修正後も失敗 | 修正の前後とも失敗（期待値の誤りが多い） |
| 修正前から成功(再現せず) | 修正前から成功しており、バグを再現できていない |
| 修正後に失敗 | 修正前は成功し、修正後に失敗（期待値が逆） |
| テスト結果なし | 例外やパッケージ不足でテスト結果が得られない |

公開済みの結果と同じ数値（推論なし 35/71、medium 50/71）になることを、このスクリプトで確認しています。
