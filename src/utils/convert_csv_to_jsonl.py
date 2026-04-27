"""
CSV 转 JSONL 格式转换工具

将 CSV 文件转换为 JSONL 格式，参考 assertflip 的 preds_assertflip_lite.jsonl 格式。
每行输出: {"instance_id": "...", "model_name_or_path": "...", "model_patch": "..."}

用法:
    # 单个文件夹，自动合并所有 CSV
    python -m src.utils.convert_csv_to_jsonl --csv outputs/ --output outputs/repro_agent_predictions.jsonl

    # 混用文件和文件夹
    python -m src.utils.convert_csv_to_jsonl --csv outputs/ --csv outputs/extra_results.csv --output outputs/repro_agent_predictions.jsonl
"""

import argparse
import json
from pathlib import Path

import pandas as pd


def resolve_csv_files(paths: list[str]) -> list[str]:
    """将文件和目录展开为 CSV 文件路径列表。"""
    csv_files = []
    for path in paths:
        p = Path(path)
        if p.is_dir():
            csv_files.extend(sorted(p.glob("*.csv")))
        else:
            csv_files.append(p)
    return [str(f) for f in csv_files]


def convert_csv_to_jsonl(
    csv_files: list[str],
    output_path: str,
    model_name: str = "ReProAgent",
    instance_id_col: str = "instance_id",
    patch_col: str = "test_case",
) -> int:
    """
    将多个 CSV 文件转换为 JSONL 格式。

    Args:
        csv_files: CSV 文件路径列表
        output_path: 输出 JSONL 文件路径
        model_name: model_name_or_path 字段值
        instance_id_col: instance_id 列名
        patch_col: model_patch 列名

    Returns:
        转换的记录数
    """
    count = 0
    with open(output_path, "w", encoding="utf-8") as out:
        for csv_file in csv_files:
            df = pd.read_csv(csv_file)
            for _, row in df.iterrows():
                record = {
                    "instance_id": row[instance_id_col],
                    "model_name_or_path": model_name,
                    "model_patch": row[patch_col],
                }
                out.write(json.dumps(record, ensure_ascii=False) + "\n")
                count += 1
    return count


def main():
    parser = argparse.ArgumentParser(description="将 CSV 文件转换为 JSONL 格式")
    parser.add_argument(
        "--csv",
        action="append",
        required=True,
        dest="csv_paths",
        help="CSV 文件或文件夹路径，可多次指定，文件夹会自动展开为其中的所有 .csv 文件",
    )
    parser.add_argument(
        "--output",
        required=True,
        help="输出 JSONL 文件路径",
    )
    parser.add_argument(
        "--model-name",
        default="ReProAgent",
        help="model_name_or_path 字段值 (默认: ReProAgent)",
    )
    parser.add_argument(
        "--instance-id-col",
        default="instance_id",
        help="instance_id 列名 (默认: instance_id)",
    )
    parser.add_argument(
        "--patch-col",
        default="test_case",
        help="model_patch 列名 (默认: test_case)",
    )
    args = parser.parse_args()

    csv_files = resolve_csv_files(args.csv_paths)
    if not csv_files:
        print("错误: 未找到任何 CSV 文件")
        return

    count = convert_csv_to_jsonl(
        csv_files=csv_files,
        output_path=args.output,
        model_name=args.model_name,
        instance_id_col=args.instance_id_col,
        patch_col=args.patch_col,
    )
    print(f"转换完成: {count} 条记录 -> {args.output}")


if __name__ == "__main__":
    main()
