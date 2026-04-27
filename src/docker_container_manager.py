"""
Docker容器管理器
用于管理SWE-Bench项目的Docker容器生命周期
"""
import os
import platform
import shlex
import threading
import traceback
from concurrent.futures import ThreadPoolExecutor, TimeoutError as FuturesTimeoutError
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Any, Tuple, Optional, List

import docker

from .logging_manager import LoggerManager


class ContainerStartupTimeout(Exception):
    """Container startup timeout exception"""
    pass


# SWE-bench imports (kept for repair/ which uses SWE-bench)
from .swebench.harness.constants import (
    LATEST,
    INSTANCE_IMAGE_BUILD_DIR,
    DOCKER_PATCH,
    DOCKER_USER,
    DOCKER_WORKDIR,
    APPLY_PATCH_FAIL,
    APPLY_PATCH_PASS,
    UTF8,
)
from .swebench.harness.docker_build import build_container, setup_logger, close_logger
from .swebench.harness.docker_utils import cleanup_container
from .swebench.harness.test_spec.test_spec import make_test_spec
# SWT-bench imports (for src/ files except repair/)
from .swtbench.docker_build import start_container as swtbench_start_container
from .swtbench.test_spec import make_test_spec as swtbench_make_test_spec
from .swtbench.utils import setup_logger as swtbench_setup_logger, close_logger as swtbench_close_logger

logger = LoggerManager().logger


class ContainerStartupTimeout(Exception):
    """Container startup timeout exception"""
    pass


@dataclass
class ContainerInfo:
    """容器信息数据类"""
    container_name: str
    container_id: str
    repo_path_in_container: str  # 容器内repo的路径
    local_mount_path: str  # 本地挂载路径
    python_executable: str  # 容器内Python可执行文件路径
    working_directory: str  # 容器内工作目录
    host_repo_path: Optional[str] = None  # 宿主机上复制的repo路径, 可能为空


class DockerContainerManager:
    """Docker容器管理器"""

    _instance = None
    _lock = threading.Lock()

    def __new__(cls, *args, **kwargs):
        if not cls._instance:
            with cls._lock:  # 保证线程安全
                if not cls._instance:
                    cls._instance = super().__new__(cls)
        return cls._instance

    def __init__(self):
        """初始化Docker容器管理器（只初始化一次）"""
        if hasattr(self, "_initialized") and self._initialized:
            return  # 避免 __init__ 重复执行
        self.client = docker.from_env()
        self.containers: Dict[str, ContainerInfo] = {}  # instance_id -> ContainerInfo
        self._initialized = True

    def build_and_start_container(
            self,
            swebench_data: Dict[str, Any],
            force_rebuild: bool = False,
            run_id: str = "agent_run",
            local_repo_path: Optional[str] = None,
            image_name: Optional[str] = None,
            work_dir: str = "/testbed",
            python_path: Optional[str] = None,
            copy_from_container: bool = True
    ) -> ContainerInfo:
        """
        为SWE-Bench实例构建并启动Docker容器

        Args:
            swebench_data: SWE-Bench数据字典，包含instance_id, repo等信息
            force_rebuild: 是否强制重建镜像
            run_id: 运行ID，用于标识不同的运行
            local_repo_path: 本地代码库路径，用于docker构建时的 COPY，避免 git clone 的网络问题
            image_name: 可选的镜像名称，如果提供则直接使用该镜像，跳过构建阶段
            work_dir: 容器内工作目录，默认为 "/testbed"
            python_path: 容器内Python可执行文件路径，如果不提供则使用默认逻辑获取
            copy_from_container: 是否要从 container 中拷贝 repo

        Returns:
            ContainerInfo: 容器信息
        """
        instance_id = swebench_data["instance_id"]
        logger.info(f"Building and starting container for {instance_id}")

        try:
            # 如果提供了image_name，跳过构建阶段，直接使用指定镜像
            if image_name:
                logger.info(f"Using provided image: {image_name}, skipping build phase")

                # 检查指定镜像是否存在
                try:
                    self.client.images.get(image_name)
                    logger.info(f"Image {image_name} found")
                except docker.errors.ImageNotFound:
                    logger.error(f"Specified image {image_name} not found")
                    raise Exception(f"Specified image {image_name} not found. Please ensure the image exists.")

                # 直接创建容器
                container_name = f"{instance_id}_{run_id}_{platform.node()}".replace("/", "_")
                container = self.client.containers.create(
                    image=image_name,
                    name=container_name,
                    detach=True,
                    command="tail -f /dev/null",  # 保持容器运行
                    working_dir=work_dir,
                    environment={
                        "INSTANCE_ID": instance_id,
                        "RUN_ID": run_id
                    }
                )

                container.start()
                logger.info(f"Container {container.name} started successfully from provided image")

            else:
                # Step 1: 创建TestSpec（原有逻辑）
                arch = platform.machine()
                if arch == "aarch64":
                    arch = "arm64"
                if arch not in ["x86_64", "arm64"]:
                    logger.warning(f"Unsupported architecture: {arch}. Defaulting to x86_64.")
                    arch = "x86_64"
                test_spec = make_test_spec(
                    swebench_data,
                    arch=arch,
                    base_image_tag=LATEST,
                    env_image_tag=LATEST,
                    instance_image_tag=LATEST,
                    local_repo_path=local_repo_path
                )
                logger.info(f"Created TestSpec for {instance_id} with arch: {arch}")

                # # Step 2: 构建环境镜像（如果需要）
                # if not force_rebuild:
                #     # 检查环境镜像是否存在
                #     try:
                #         self.client.images.get(test_spec.env_image_key)
                #         logger.info(f"Environment image {test_spec.env_image_key} already exists")
                #     except docker.errors.ImageNotFound:
                #         logger.info(f"Environment image {test_spec.env_image_key} not found, building...")
                #         build_env_images(
                #             self.client,
                #             [swebench_data],
                #             force_rebuild=False,
                #             env_image_tag=LATEST,
                #             instance_image_tag=LATEST,
                #             max_workers=1,
                #             local_repo_path=local_repo_path
                #         )
                # else:
                #     logger.info("Force rebuilding environment image...")
                #     build_env_images(
                #         self.client,
                #         [swebench_data],
                #         force_rebuild=True,
                #         env_image_tag=LATEST,
                #         instance_image_tag=LATEST,
                #         max_workers=1,
                #         local_repo_path=local_repo_path
                #     )

                # Step 3: 构建并启动容器
                build_dir = INSTANCE_IMAGE_BUILD_DIR / test_spec.instance_image_key.replace(
                    ":", "__"
                )
                container_logger = setup_logger(
                    instance_id,
                    Path(build_dir) / "container_build.log"
                )

                try:
                    # 构建容器（会自动构建实例镜像）
                    container = build_container(
                        test_spec=test_spec,
                        client=self.client,
                        run_id=run_id,
                        logger=container_logger,
                        nocache=force_rebuild,
                        force_rebuild=force_rebuild
                    )

                    container.start()
                    logger.info(f"Container {container.name} started successfully")
                finally:
                    close_logger(container_logger)

            # Step 4: 确定容器内的路径信息
            repo_path_in_container = work_dir  # 使用传入的工作目录
            if python_path:
                python_executable = python_path
                logger.info(f"Using provided Python path: {python_path}")
            else:
                python_executable = self._get_python_executable_path(container)
                logger.info(f"Using detected Python path: {python_executable}")

            # Step 5: 创建容器信息对象（用于copy_repo_from_container）
            container_info = ContainerInfo(
                container_name=container.name,
                container_id=container.id,
                repo_path_in_container=repo_path_in_container,
                local_mount_path=work_dir,
                python_executable=python_executable,
                working_directory=repo_path_in_container,
                host_repo_path=None
            )

            # 复制repo到宿主机
            if copy_from_container:
                host_repo_path = self.copy_repo_from_container(
                    container_info=container_info,
                    dest_path="/tmp",
                    source_path=work_dir
                )

                # 更新容器信息对象
                container_info.host_repo_path = host_repo_path
                logger.info(f"Successfully copied container {work_dir} to host {host_repo_path}")

            # 保存容器信息
            self.containers[instance_id] = container_info
            logger.info(f"Container info saved for {instance_id}")

            return container_info

        except Exception as e:
            tb_str = traceback.format_exc()
            logger.error(
                f"Failed to build and start container for {instance_id}: {type(e).__name__}: {e}\nTraceback:\n{tb_str}")
            # 清理资源
            self._cleanup_instance(instance_id)
            raise

    def copy_repo_from_container(self, container_info: ContainerInfo, dest_path: str,
                                 source_path: str = "/testbed") -> str:
        """
        从容器内指定路径拷贝代码到宿主机路径

        Args:
            container_info: 容器信息
            dest_path: 宿主机目标目录
            source_path: 容器内源路径，默认为 "/testbed"

        Returns:
            str: 复制后的宿主机路径
        """

        try:
            container = self.client.containers.get(container_info.container_id)

            # 从容器中打包指定路径
            stream, stat = container.get_archive(source_path)

            # 读取 tar 数据
            import io
            file_like = io.BytesIO()
            for chunk in stream:
                file_like.write(chunk)
            file_like.seek(0)

            # 创建基于instance_id的唯一目录以避免并发冲突
            import uuid
            unique_id = uuid.uuid4().hex[:8]  # 使用短UUID避免路径过长
            instance_id = container_info.container_name.split("_")[0]  # 从容器名提取instance_id
            source_dir_name = os.path.basename(source_path.rstrip('/'))
            unique_dir = os.path.join(dest_path, f"{source_dir_name}_{instance_id}_{unique_id}")

            # 确保目标目录存在
            os.makedirs(unique_dir, exist_ok=True)

            # 解压 tar 到唯一目录，并将源目录中的内容直接提取到unique_dir
            import tarfile
            with tarfile.open(fileobj=file_like) as tar:
                # 获取tar文件中的所有成员
                members = tar.getmembers()
                # 过滤掉根目录，只提取源目录下的内容
                source_prefix = f"{source_dir_name}/"
                for member in members:
                    if member.path.startswith(source_prefix):
                        # 去掉前缀，将文件直接提取到unique_dir
                        member.path = member.path[len(source_prefix):]
                        if member.path:  # 确保不是空路径（即不是根目录本身）
                            tar.extract(member, path=unique_dir)

            logger.info(f"Copied {source_path} from container {container_info.container_id} to {unique_dir}")
            return unique_dir

        except Exception as e:
            logger.error(f"Failed to copy repo from container {container_info.container_id}: {e}")
            raise

    def _get_python_executable_path(self, container) -> str:
        """获取容器内Python可执行文件路径"""
        # SWE-Bench 容器中的 python 环境固定是这个路径
        return "/opt/miniconda3/envs/testbed/bin/python"

    def start_container_from_existing_image(
            self,
            swebench_data: Dict[str, Any],
            run_id: str = "agent_run",
            container_key: str = None,
            image_name: Optional[str] = None,
    ) -> ContainerInfo:
        """
        从已存在的镜像启动Docker容器，避免重新构建

        Args:
            swebench_data: SWE-Bench数据字典，包含instance_id, repo等信息
            run_id: 运行ID，用于标识不同的运行
            container_key: 用于在containers字典中存储容器信息的key，如果为None则使用instance_id
            image_name: 要启动的镜像名，如果提供则直接启动

        Returns:
            ContainerInfo: 容器信息
        """
        instance_id = swebench_data["instance_id"]
        # 如果没有提供container_key，则使用instance_id
        if container_key is None:
            container_key = instance_id

        logger.info(f"Starting container from existing image for {instance_id}")

        try:
            test_spec = None
            if not image_name:
                # Step 1: 创建TestSpec以获取镜像名称
                arch = platform.machine()
                if arch == "aarch64":
                    arch = "arm64"
                if arch not in ["x86_64", "arm64"]:
                    logger.warning(f"Unsupported architecture: {arch}. Defaulting to x86_64.")
                    arch = "x86_64"
                test_spec = make_test_spec(
                    swebench_data,
                    arch=arch,
                    base_image_tag=LATEST,
                    env_image_tag=LATEST,
                    instance_image_tag=LATEST
                )
                logger.info(f"Created TestSpec for {instance_id} with arch: {arch}")
            else:
                logger.info(f"Using image name: {image_name}")

            # Step 2: 检查实例镜像是否存在
            image_name_to_start = image_name or test_spec.instance_image_key
            try:
                image = self.client.images.get(image_name_to_start)
                logger.info(f"Instance image {image_name_to_start} found")
            except docker.errors.ImageNotFound:
                logger.error(
                    f"Instance image {image_name_to_start} not found. Cannot start container without building.")
                raise Exception(
                    f"Instance image {image_name_to_start} not found. Please build the image first.")

            # Step 3: 直接启动容器，使用已存在的镜像
            container_name = f"{instance_id}_{run_id}_{platform.node()}".replace("/", "_")

            # 创建容器
            container = self.client.containers.create(
                image=image_name_to_start,
                name=container_name,
                detach=True,
                command="tail -f /dev/null",  # 保持容器运行
                working_dir="/testbed",
                environment={
                    "INSTANCE_ID": instance_id,
                    "RUN_ID": run_id
                }
            )

            # 启动容器
            container.start()
            logger.info(f"Container {container.name} started successfully from existing image")

            # Step 4: 确定容器内的路径信息
            repo_path_in_container = "/testbed"  # SWE-Bench标准工作目录
            python_executable = self._get_python_executable_path(container)

            # Step 5: 创建容器信息对象
            container_info = ContainerInfo(
                container_name=container.name,
                container_id=container.id,
                repo_path_in_container=repo_path_in_container,
                local_mount_path="/testbed",
                python_executable=python_executable,
                working_directory=repo_path_in_container,
                host_repo_path=None
            )

            # 检查是否要覆盖已有的容器信息
            if container_key in self.containers:
                logger.warning(f"Container info with key {container_key} already exists. It will be overwritten.")

            # 保存容器信息
            self.containers[container_key] = container_info
            logger.info(f"Container info saved for {container_key}")

            return container_info

        except Exception as e:
            logger.error(f"Failed to start container from existing image for {instance_id}: {e}")
            # 清理资源
            self._cleanup_instance(container_key)
            raise

    def execute_command(self, container_info: ContainerInfo, command: str | List[str]) -> Dict[str, Any]:
        """
        在容器中执行命令

        Args:
            container_info: container info
            command: 要执行的命令

        Returns:
            执行结果字典
        """

        try:
            container = self.client.containers.get(container_info.container_id)

            # 命令预处理
            if isinstance(command, str):
                # 判断是否已经被包裹了
                if command.strip().startswith(("/bin/sh -c", "sh -c")):
                    # 已经有 /bin/sh -c，不再重复包裹
                    command = shlex.split(command)
                else:
                    # 没有包裹，就加一层 shell
                    command = ["/bin/sh", "-c", command]

            # 记录处理后的命令
            logger.info(f"Processed command: {command}")

            # 在容器中执行命令
            result = container.exec_run(
                command,
                workdir=container_info.working_directory,
                demux=True
            )
            stdout, stderr = result.output

            return {
                "status": "success" if result.exit_code == 0 else "failure",
                "data": {
                    "stdout": stdout.decode("utf-8", errors="ignore") if stdout else "",
                    "stderr": stderr.decode("utf-8", errors="ignore") if stderr else "",
                    "return_code": result.exit_code
                },
                "error_message": None if result.exit_code == 0 else f"Command failed with exit code {result.exit_code}"
            }

        except Exception as e:
            return {
                "status": "failure",
                "data": None,
                "error_message": f"Error executing command in container: {str(e)}"
            }

    def apply_patch_in_container(self, container_info: ContainerInfo, patch_content: str) -> Tuple[bool, str]:
        """
        在容器中应用patch

        Args:
            container_info: Container Info
            patch_content: patch内容

        Returns:
            (成功状态, 错误消息或成功信息)
        """
        try:
            container = self.client.containers.get(container_info.container_id)

            # 记录patch内容用于调试
            logger.debug(f"Applying patch in container: {container_info.container_name}")
            logger.debug(f"Patch content: {patch_content}")

            # 将patch内容写入容器中的临时文件 (使用SWE-Bench定义的路径)
            patch_file_path = DOCKER_PATCH

            # 使用heredoc写入patch内容到容器中
            heredoc_delimiter = "EOF_PATCH_DELIMITER"
            write_patch_cmd = f"cat > {patch_file_path} <<'{heredoc_delimiter}'\n{patch_content}\n{heredoc_delimiter}"

            write_result = container.exec_run(
                ["/bin/bash", "-c", write_patch_cmd],
                workdir=DOCKER_WORKDIR,  # 使用SWE-Bench定义的工作目录
                user=DOCKER_USER  # 使用SWE-Bench定义的用户 (root)
            )

            if write_result.exit_code != 0:
                error_output = write_result.output.decode(UTF8, errors='ignore') if write_result.output else ""
                logger.error(f"Failed to write patch file: {error_output}")
                return False, f"Failed to write patch file: {error_output}"

            # 尝试不同的git apply命令 (与SWE-Bench保持一致)
            git_apply_cmds = [
                f"git apply --verbose {patch_file_path}",
                f"git apply --verbose --reject {patch_file_path}",
                f"patch --batch --fuzz=5 -p1 -i {patch_file_path}"
            ]

            output = None
            for apply_cmd in git_apply_cmds:
                logger.info(f"Trying patch application with: {apply_cmd}")
                result = container.exec_run(
                    apply_cmd,
                    workdir=DOCKER_WORKDIR,  # 使用SWE-Bench定义的工作目录
                    user=DOCKER_USER  # 使用SWE-Bench定义的用户 (root)
                )

                if result.exit_code == 0:
                    output = result.output.decode(UTF8, errors='ignore') if result.output else ""
                    logger.info(f"Patch applied successfully with: {apply_cmd}")
                    logger.info(f"Apply output: {output}")

                    # 清理临时patch文件
                    container.exec_run(f"rm -f {patch_file_path}", user=DOCKER_USER)

                    return True, f"{APPLY_PATCH_PASS}:\n{output}"  # 使用SWE-Bench定义的成功标识
                else:
                    output = result.output.decode(UTF8, errors='ignore') if result.output else ""
                    logger.warning(f"Patch application failed with {apply_cmd}: {output}")

            # 所有方法都失败了
            # 清理临时patch文件
            container.exec_run(f"rm -f {patch_file_path}", user=DOCKER_USER)
            return False, f"{APPLY_PATCH_FAIL}:\n{output}"  # 使用SWE-Bench定义的失败标识

        except Exception as e:
            logger.error(f"Error applying patch in container: {e}")
            return False, f"Error applying patch in container: {str(e)}"

    def cleanup_instance(self, instance_id: str):
        """清理指定实例的资源"""
        self._cleanup_instance(instance_id)

    def _cleanup_instance(self, instance_id: str):
        """内部清理方法"""
        logger.info(f"Cleaning up resources for {instance_id}")

        # 清理容器
        container_info = self.containers.get(instance_id)
        if container_info:
            try:
                container = self.client.containers.get(container_info.container_id)
                cleanup_container(self.client, container, logger)
            except docker.errors.NotFound:
                logger.info(f"Container {container_info.container_id} not found, already cleaned up")
            except Exception as e:
                logger.error(f"Error cleaning up container: {e}")

        # 清理内存中的记录
        self.containers.pop(instance_id, None)

    def cleanup_all(self):
        """清理所有资源"""
        logger.info("Cleaning up all container resources")
        instance_ids = list(self.containers.keys())
        for instance_id in instance_ids:
            self._cleanup_instance(instance_id)

    def __del__(self):
        """析构函数，确保资源清理"""
        try:
            self.cleanup_all()
        except:
            pass

    def cleanup_host_repo(self, host_repo_path: str) -> bool:
        """
        清理从容器复制到宿主机的repo目录
        
        Args:
            host_repo_path (str): 宿主机上的repo路径
            
        Returns:
            bool: 是否成功清理
        """
        try:
            import shutil
            if host_repo_path and os.path.exists(host_repo_path):
                # 确保我们删除的是我们创建的目录，而不是系统重要目录
                if "/testbed_" in host_repo_path and (
                        "/tmp/" in host_repo_path or "/testbed_" in host_repo_path.split("/")[1:]):
                    shutil.rmtree(host_repo_path)
                    logger.info(f"Successfully cleaned up host repo path: {host_repo_path}")
                    return True
                else:
                    logger.warning(f"Skipping cleanup of {host_repo_path} as it doesn't match expected pattern")
                    return False
            return True
        except Exception as e:
            logger.error(f"Failed to cleanup host repo path {host_repo_path}: {e}")
            return False

    def build_and_start_container_swt(
            self,
            instance: Dict[str, Any],
            force_rebuild: bool = False,
            run_id: str = "agent_run",
            work_dir: str = "/testbed",
            python_path: Optional[str] = None,
            copy_from_container: bool = True,
            local_repo_path: Optional[str] = None
    ) -> ContainerInfo:
        """
        为SWT-Bench实例构建并启动Docker容器（使用SWT-bench harness）

        Args:
            instance: SWT-Bench实例数据字典，包含instance_id, repo等信息
            force_rebuild: 是否强制重建镜像
            run_id: 运行ID，用于标识不同的运行
            work_dir: 容器内工作目录，默认为 "/testbed"
            python_path: 容器内Python可执行文件路径，如果不提供则使用默认逻辑获取
            copy_from_container: 是否要从容器中拷贝repo

        Returns:
            ContainerInfo: 容器信息
        """
        instance_id = instance["instance_id"]
        logger.info(f"Building and starting container for {instance_id} via SWT-bench harness")

        try:
            # Step 1: 创建TestSpec（SWT-bench版本）
            arch = platform.machine()
            if arch == "aarch64":
                arch = "arm64"
            if arch not in ["x86_64", "arm64"]:
                logger.warning(f"Unsupported architecture: {arch}. Defaulting to x86_64.")
                arch = "x86_64"

            test_spec = swtbench_make_test_spec(instance)
            exec_spec = test_spec.exec_spec
            exec_spec.arch = arch
            exec_spec.force_rebuild = force_rebuild
            exec_spec.rm_image = False
            exec_spec.run_id = run_id
            exec_spec.local_repo_path = local_repo_path
            logger.info(f"Created TestSpec for {instance_id} with arch: {arch}")

            # Step 2: 设置日志
            build_dir = Path(f"/tmp/swtbench_builds/{instance_id}")
            container_logger = swtbench_setup_logger(
                instance_id,
                build_dir / "container_build.log"
            )

            # Step 3: 启动容器（SWT-bench版本）- with 60 minute timeout control
            CONTAINER_STARTUP_TIMEOUT = 3600  # 60 minutes in seconds

            def _start_container_with_timeout():
                """Helper function to start container in a thread-safe manner"""
                try:
                    container = swtbench_start_container(
                        exec_spec=exec_spec,
                        client=self.client,
                        logger=container_logger,
                        build_mode="api",
                    )
                    logger.info(f"Container {container.name} started successfully via SWT-bench")
                    return container
                finally:
                    swtbench_close_logger(container_logger)

            try:
                with ThreadPoolExecutor(max_workers=1) as executor:
                    future = executor.submit(_start_container_with_timeout)
                    container = future.result(timeout=CONTAINER_STARTUP_TIMEOUT)
            except FuturesTimeoutError:
                logger.error(f"Container startup timed out after {CONTAINER_STARTUP_TIMEOUT} seconds for {instance_id}")
                swtbench_close_logger(container_logger)
                self._cleanup_instance(instance_id)
                raise ContainerStartupTimeout(
                    f"Container startup timed out after {CONTAINER_STARTUP_TIMEOUT} seconds for {instance_id}"
                )

            # Step 4: 确定容器内的路径信息
            repo_path_in_container = exec_spec.repo_directory  # e.g., "/testbed"
            if python_path:
                python_executable = python_path
                logger.info(f"Using provided Python path: {python_path}")
            else:
                python_executable = self._get_python_executable_path(container)
                logger.info(f"Using detected Python path: {python_executable}")

            # Step 5: 创建容器信息对象（用于copy_repo_from_container）
            container_info = ContainerInfo(
                container_name=container.name,
                container_id=container.id,
                repo_path_in_container=repo_path_in_container,
                local_mount_path=work_dir,
                python_executable=python_executable,
                working_directory=repo_path_in_container,
                host_repo_path=None
            )

            # 复制repo到宿主机
            if copy_from_container:
                host_repo_path = self.copy_repo_from_container(
                    container_info=container_info,
                    dest_path="/tmp",
                    source_path=work_dir
                )
                container_info.host_repo_path = host_repo_path
                logger.info(f"Successfully copied container {work_dir} to host {host_repo_path}")

            # 保存容器信息
            self.containers[instance_id] = container_info
            logger.info(f"Container info saved for {instance_id}")

            return container_info

        except Exception as e:
            tb_str = traceback.format_exc()
            logger.error(
                f"Failed to build and start container for {instance_id}: {type(e).__name__}: {e}\nTraceback:\n{tb_str}")
            self._cleanup_instance(instance_id)
            raise


_docker_manager = None


def get_docker_manager() -> DockerContainerManager:
    global _docker_manager
    if _docker_manager is None:
        _docker_manager = DockerContainerManager()
    return _docker_manager
