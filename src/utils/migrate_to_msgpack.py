#!/usr/bin/env python3
"""
迁移脚本：将 outputs 目录下的 kg.json 和 tags.jsonl 文件转换为 msgpack 格式

功能：
- 扫描 outputs 目录下所有子目录
- 将 kg.json 转换为 kg.msgpack
- 将 tags.jsonl 转换为 tags.msgpack
- 保留原文件作为备份（可选删除）
- 提供迁移进度反馈
"""

import argparse
import json
import logging
import sys
from pathlib import Path
from typing import Generator, Tuple, Dict, Any

import msgpack


def setup_logging(verbose: bool = False) -> logging.Logger:
    """设置日志记录"""
    level = logging.DEBUG if verbose else logging.INFO
    logging.basicConfig(
        level=level,
        format='%(asctime)s - %(levelname)s - %(message)s',
        datefmt='%Y-%m-%d %H:%M:%S'
    )
    return logging.getLogger(__name__)


def find_files_to_migrate(outputs_dir: Path) -> Generator[Tuple[Path, str], None, None]:
    """
    查找需要迁移的文件
    
    Args:
        outputs_dir: outputs 目录路径
        
    Yields:
        (file_path, file_type) 元组，file_type 为 'kg' 或 'tags'
    """
    for subdir in outputs_dir.iterdir():
        if not subdir.is_dir():
            continue

        # 查找 kg.json
        kg_file = subdir / "kg.json"
        if kg_file.exists():
            yield (kg_file, 'kg')

        # 查找 tags.jsonl
        tags_file = subdir / "tags.jsonl"
        if tags_file.exists():
            yield (tags_file, 'tags')


def load_json_file(file_path: Path) -> Any:
    """加载 JSON 文件"""
    with open(file_path, 'r', encoding='utf-8') as f:
        return json.load(f)


def load_jsonl_file(file_path: Path) -> list:
    """加载 JSONL 文件"""
    data = []
    with open(file_path, 'r', encoding='utf-8') as f:
        for line in f:
            line = line.strip()
            if line:
                data.append(json.loads(line))
    return data


def save_msgpack_file(data: Any, file_path: Path) -> None:
    """保存为 msgpack 格式"""
    with open(file_path, 'wb') as f:
        msgpack.pack(data, f, use_bin_type=True)


def get_file_size_mb(file_path: Path) -> float:
    """获取文件大小（MB）"""
    return file_path.stat().st_size / (1024 * 1024)


def migrate_file(file_path: Path, file_type: str, logger: logging.Logger,
                 backup: bool = True) -> Dict[str, Any]:
    """
    迁移单个文件
    
    Args:
        file_path: 源文件路径
        file_type: 文件类型 ('kg' 或 'tags')
        logger: 日志记录器
        backup: 是否保留原文件作为备份
        
    Returns:
        包含迁移结果的字典
    """
    result = {
        'file': str(file_path),
        'type': file_type,
        'success': False,
        'original_size_mb': 0,
        'msgpack_size_mb': 0,
        'compression_ratio': 0,
        'error': None
    }

    try:
        # 记录原始文件大小
        result['original_size_mb'] = get_file_size_mb(file_path)

        logger.info(f"正在迁移 {file_type} 文件: {file_path}")
        logger.debug(f"原始文件大小: {result['original_size_mb']:.2f} MB")

        # 加载数据
        if file_type == 'kg':
            data = load_json_file(file_path)
        elif file_type == 'tags':
            data = load_jsonl_file(file_path)
        else:
            raise ValueError(f"不支持的文件类型: {file_type}")

        # 生成输出文件路径
        msgpack_path = file_path.with_suffix('.msgpack')

        # 保存为 msgpack
        save_msgpack_file(data, msgpack_path)

        # 记录压缩后文件大小
        result['msgpack_size_mb'] = get_file_size_mb(msgpack_path)
        result['compression_ratio'] = result['original_size_mb'] / result['msgpack_size_mb'] if result[
                                                                                                    'msgpack_size_mb'] > 0 else 0

        logger.info(f"✅ 迁移成功: {msgpack_path}")
        logger.info(
            f"   压缩比: {result['compression_ratio']:.2f}x ({result['original_size_mb']:.2f}MB → {result['msgpack_size_mb']:.2f}MB)")

        # 处理原文件备份
        if backup:
            backup_path = file_path.with_suffix(file_path.suffix + '.backup')
            file_path.rename(backup_path)
            logger.debug(f"原文件已备份至: {backup_path}")
        else:
            file_path.unlink()
            logger.debug(f"原文件已删除: {file_path}")

        result['success'] = True

    except Exception as e:
        error_msg = f"迁移失败: {str(e)}"
        logger.error(f"❌ {file_path} - {error_msg}")
        result['error'] = error_msg

    return result


def print_summary(results: list, logger: logging.Logger) -> None:
    """打印迁移总结"""
    total_files = len(results)
    successful = sum(1 for r in results if r['success'])
    failed = total_files - successful

    total_original_size = sum(r['original_size_mb'] for r in results if r['success'])
    total_msgpack_size = sum(r['msgpack_size_mb'] for r in results if r['success'])
    overall_compression = total_original_size / total_msgpack_size if total_msgpack_size > 0 else 0

    logger.info("\n" + "=" * 60)
    logger.info("迁移总结")
    logger.info("=" * 60)
    logger.info(f"总文件数: {total_files}")
    logger.info(f"成功迁移: {successful}")
    logger.info(f"失败: {failed}")
    logger.info(f"总压缩比: {overall_compression:.2f}x")
    logger.info(f"总空间节省: {total_original_size - total_msgpack_size:.2f}MB")

    # 按文件类型统计
    kg_results = [r for r in results if r['type'] == 'kg' and r['success']]
    tags_results = [r for r in results if r['type'] == 'tags' and r['success']]

    if kg_results:
        kg_compression = sum(r['compression_ratio'] for r in kg_results) / len(kg_results)
        logger.info(f"kg.json 平均压缩比: {kg_compression:.2f}x ({len(kg_results)} 个文件)")

    if tags_results:
        tags_compression = sum(r['compression_ratio'] for r in tags_results) / len(tags_results)
        logger.info(f"tags.jsonl 平均压缩比: {tags_compression:.2f}x ({len(tags_results)} 个文件)")

    # 显示失败的文件
    if failed > 0:
        logger.warning(f"\n失败的文件:")
        for result in results:
            if not result['success']:
                logger.warning(f"  - {result['file']}: {result['error']}")


def main():
    """主函数"""
    parser = argparse.ArgumentParser(description='将 kg.json 和 tags.jsonl 文件迁移为 msgpack 格式')
    parser.add_argument('--outputs-dir', '-d', type=Path,
                        help='outputs 目录路径（默认: ../../outputs）')
    parser.add_argument('--no-backup', action='store_true',
                        help='不保留原文件备份（直接删除原文件）')
    parser.add_argument('--verbose', '-v', action='store_true',
                        help='显示详细日志')
    parser.add_argument('--dry-run', action='store_true',
                        help='试运行模式，只显示将要处理的文件，不执行实际迁移')

    args = parser.parse_args()

    # 设置日志
    logger = setup_logging(args.verbose)

    # 确定 outputs 目录
    if args.outputs_dir:
        outputs_dir = args.outputs_dir
    else:
        # 脚本位于 src/utils/，outputs 目录在项目根目录
        script_dir = Path(__file__).parent
        outputs_dir = script_dir.parent.parent / "outputs"

    if not outputs_dir.exists():
        logger.error(f"outputs 目录不存在: {outputs_dir}")
        sys.exit(1)

    logger.info(f"扫描目录: {outputs_dir}")

    # 查找需要迁移的文件
    files_to_migrate = list(find_files_to_migrate(outputs_dir))

    if not files_to_migrate:
        logger.info("未找到需要迁移的文件 (kg.json 或 tags.jsonl)")
        return

    logger.info(f"找到 {len(files_to_migrate)} 个文件需要迁移")

    # 试运行模式
    if args.dry_run:
        logger.info("\n试运行模式 - 将要处理的文件:")
        for file_path, file_type in files_to_migrate:
            size_mb = get_file_size_mb(file_path)
            logger.info(f"  {file_type}: {file_path} ({size_mb:.2f}MB)")
        return

    # 执行迁移
    results = []
    for i, (file_path, file_type) in enumerate(files_to_migrate, 1):
        logger.info(f"\n进度 [{i}/{len(files_to_migrate)}]")
        result = migrate_file(file_path, file_type, logger, backup=not args.no_backup)
        results.append(result)

    # 打印总结
    print_summary(results, logger)


if __name__ == "__main__":
    main()
