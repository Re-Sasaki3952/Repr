# 元の ReProAgent からの修正一覧

[iSEngLab/ReProAgent](https://github.com/iSEngLab/ReProAgent)（`99b112b`）から、gpt-5.4-mini での追試のために変えた箇所の一覧。
採点の処理（`src/swtbench/grading.py`）とエージェントのプロンプトは変えていない。

差分は次で確認できる。

```bash
git diff 99b112b...claude/cloud-run -- src pyproject.toml data .gitignore
```

## 1. モデルの提供終了への対応（全件に影響）

| 箇所 | 修正 | 理由 |
|---|---|---|
| `src/config.py` | `gpt-5-mini` → `gpt-5.4-mini` | gpt-5-mini の提供が終了した |
| `src/config.py` | reasoning effort を `medium` と明示（`REPRO_REASONING_EFFORT` で変更可） | gpt-5-mini の既定は medium、gpt-5.4-mini の既定は none |
| `src/config.py` | Responses API を使用（`store=False`） | Chat Completions では、ツールと reasoning effort を併用できない |
| `src/stream_handler.py` | 応答のリスト形式を文字列に変換 | Responses API は応答の形式が違う |

コミット: `e0a8f50`

## 2. ReProAgent 本体を動かすための修正（全件に影響）

| 箇所 | 修正 | 理由 |
|---|---|---|
| `pyproject.toml`, `uv.lock` | tree-sitter 0.25.1 → 0.21.3 | 0.25.1 は `tree-sitter-languages` と合わず、`get_parser` が `TypeError: __init__() takes exactly 1 argument (2 given)` になる |
| 同上 | `grep-ast` を 0.4 未満に固定、`tree-sitter-language-pack` を削除 | 上の tree-sitter の版に合わせるため |
| 同上 | `gitpython`, `ruamel-yaml` を追加 | コードで使われているのに、依存関係に書かれていない |
| `src/main.py` | `/root/zy` 固定だったリポジトリの場所を `REPRO_LOCAL_REPO_DIR` で指定。未指定なら GitHub から取得 | 作者の環境にしかないパスだった |
| `data/swt_filter_cases*.txt` | SWT-bench 公式（logic-star-ai/swt-bench の `dataset/`）のファイルを追加 | `src/swtbench/dataset.py` が読むが、公開リポジトリに含まれていない |

コミット: `e0a8f50`、`0a9045b`（data）

## 3. テスト環境のバージョン問題（7 件だけに適用）

`src/swtbench/docker_build.py` の `_inject_compat_fixes`。`REPRO_COMPAT_ENVS` に書いた環境のイメージにだけ働き、未設定なら何もしない。

| 対象 | 修正 | 理由 |
|---|---|---|
| sklearn 4 件、pylint 3 件 | `pip<25.3` | 新しい pip で、古い方式（`setup.py develop`）の開発用インストールが廃止された |
| 同じ 7 件（必要なのは sklearn） | `QT_XCB_GL_INTEGRATION=none` | conda の qt-main の有効化処理が、`set -u` のもとで未定義の変数を読んで止まる。空の値では、conda の解除処理が変数を消すため 2 回目の有効化で止まる |
| sklearn 4 件のみ | `setuptools<80` | 新しい版では開発用インストールが毎回の再コンパイルになり、生成時の 300 秒の制限を超える |

- 対象: sklearn 25500 / 25570 / 25638 / 25747、pylint 7114 / 7228 / 7993
- 7 件とも論文の集計（267 件）に含まれないので、論文との 267 件の比較には影響しない
- sklearn の 4 件は、修正が不十分なまま一度生成したため、修正後に生成からやり直した（[main_medium/README.md](cloud/main_medium/README.md)）

コミット: `4436234`, `374d465`, `f194999`

## 4. クラウドで動かすための修正

どちらも `src/swtbench/docker_build.py` にあり、環境変数が未設定なら何もしない。

| 箇所 | 環境変数 | 修正 | 理由 |
|---|---|---|---|
| `_inject_extra_ca` | `EXTRA_CA_BUNDLE` | イメージに通信用の証明書を追加 | クラウドの通信は中継サーバーを通るため、証明書がないとダウンロードに失敗する |
| `_inject_mpl_cache` | `MPL_DOWNLOAD_CACHE` | matplotlib のビルドに使う freetype / qhull を事前に配置 | 同じ理由でダウンロードに失敗する。置いたのは matplotlib のハッシュと一致する同一のファイル |

ほかに、`.gitignore` に実行時の生成物を追加し、並列実行・再試行・ディスク掃除・点検・集計のスクリプトを `replication/cloud/scripts/` に追加した。

コミット: `0a9045b`, `6722bdb`

## 5. 問題はあるが、修正しなかったもの

| 対象 | 状態 |
|---|---|
| sphinx 8435 / 8474 / 8506 / 8595 / 8721 / 8801 | 正解テストも F2P にならない。6 件とも、sphinx が読み込む `roman` / `docutils.utils.roman` が環境になく、`ModuleNotFoundError` になる |
| pylint 6506 / 7080 | 正解テストも F2P にならない（`No such message id or symbol 'c-extension-no-member'`） |
| matplotlib 23299 | 正解テストのファイルが新しい pytest で読み込めない。生成テストは F2P になり、成功と判定された |

sphinx と pylint の 8 件は論文でも失敗しており、条件を変えないために手を加えていない。

## 結果への影響

- 論文との差に最も影響しうるのは 1 のモデル変更。
- 2 の tree-sitter は、エージェントがコードの構造を調べる機能（`src/knowledge_graph/`）に関わる。公開版の指定のままでは解析器を作れないため、論文の実験で使われた版は分からない。
- これらとは別に、版が固定されていない依存パッケージは、イメージを作った時期によって論文と異なる可能性がある。
