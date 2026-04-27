#!/usr/bin/env python3
"""
将 parquet 文件转换为 CSV 文件以便人类可读
"""

import sys
from pathlib import Path

import pandas as pd


def convert_parquet_to_csv(parquet_file_path, csv_file_path):
    """
    将 parquet 文件转换为 CSV 文件
    
    Args:
        parquet_file_path (str): parquet 文件路径
        csv_file_path (str): 输出 CSV 文件路径
    """
    try:
        # 读取 parquet 文件
        df = pd.read_parquet(parquet_file_path)
        print(f"成功读取 parquet 文件: {parquet_file_path}")
        print(f"数据形状: {df.shape}")
        print(f"列名: {list(df.columns)}")

        # 保存为 CSV 文件
        df.to_csv(csv_file_path, index=False)
        print(f"成功转换并保存为 CSV 文件: {csv_file_path}")

        # 显示前几行数据
        print("\n前 5 行数据预览:")
        print(df.head())

        return True
    except Exception as e:
        print(f"转换过程中出现错误: {str(e)}")
        return False


def main():
    # 设置路径
    project_dir = Path(__file__).parent
    data_dir = project_dir / "data"
    output_dir = project_dir / "outputs"

    # 确保输出目录存在
    output_dir.mkdir(exist_ok=True)

    # 查找 parquet 文件
    parquet_files = list(data_dir.glob("*.parquet"))

    if not parquet_files:
        print("在 data 目录中未找到 parquet 文件")
        return False

    print(f"找到 {len(parquet_files)} 个 parquet 文件")

    # 转换每个 parquet 文件
    for parquet_file in parquet_files:
        # 生成 CSV 文件名
        csv_filename = parquet_file.stem + ".csv"
        csv_file_path = output_dir / csv_filename

        print(f"\n正在处理: {parquet_file.name}")
        success = convert_parquet_to_csv(str(parquet_file), str(csv_file_path))

        if not success:
            return False

    print(f"\n所有文件已成功转换并保存到: {output_dir}")
    return True


if __name__ == "__main__":
    success = main()
    sys.exit(0 if success else 1)
