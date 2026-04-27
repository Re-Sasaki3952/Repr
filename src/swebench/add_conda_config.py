from pathlib import Path
from ruamel.yaml import YAML

yaml = YAML()
yaml.indent(mapping=2, sequence=4, offset=2)

# 要添加的信息
extra_config = {
    "show_channel_urls": True,
    "default_channels": [
        "https://mirrors.tuna.tsinghua.edu.cn/anaconda/pkgs/main",
        "https://mirrors.tuna.tsinghua.edu.cn/anaconda/pkgs/r",
        "https://mirrors.tuna.tsinghua.edu.cn/anaconda/pkgs/msys2",
    ],
    "custom_channels": {
        "conda-forge": "https://mirrors.tuna.tsinghua.edu.cn/anaconda/cloud",
        "pytorch": "https://mirrors.tuna.tsinghua.edu.cn/anaconda/cloud",
    },
}


def patch_environment_yml(file_path: Path):
    with open(file_path, "r", encoding="utf-8") as f:
        env_data = yaml.load(f)

    if not isinstance(env_data, dict):
        print(f"⚠️ {file_path} 不是合法的 YAML 文件，跳过")
        return

    # 添加/覆盖配置
    for key, value in extra_config.items():
        env_data[key] = value

    # 写回文件，保持缩进
    with open(file_path, "w", encoding="utf-8") as f:
        yaml.dump(env_data, f)

    print(f"✅ 已更新: {file_path}")


def batch_patch(root_dir: str):
    root = Path(root_dir)
    for file_path in root.rglob("environment.yml"):
        patch_environment_yml(file_path)


if __name__ == "__main__":
    # 修改这里，指定要批量处理的目录
    batch_patch("./resources")  # 当前目录及子目录