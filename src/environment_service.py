import hashlib
import os
import subprocess
import threading
import time
import traceback
from pathlib import Path
from typing import Dict, Any, Optional

from .docker_container_manager import get_docker_manager
from .logging_manager import LoggerManager
from .swtbench.grading import get_logs_eval
from .swtbench.run_evaluation import run_eval_exec_spec
from .swtbench.test_spec import make_test_spec
from .swtbench.utils import get_test_directives

# 获取全局logger实例
logger = LoggerManager().logger


def singleton(cls):
    instances = {}

    def get_instance(*args, **kwargs):
        if cls not in instances:  # 如果实例不存在
            instances[cls] = cls(*args, **kwargs)  # 创建并保存实例
        return instances[cls]

    return get_instance


def check_infor(func):
    def wrapper(self, *args, **kwargs):
        missing = []
        if self.test_file_name is None:
            missing.append("test_file_name")
        if self.test_code is None:
            missing.append("test_code")
        if self.base_path is None:
            missing.append("base_path")
        if missing:
            raise Exception(f"The following variables must be set before running test: {', '.join(missing)}.")
        return func(self, *args, **kwargs)

    return wrapper


@singleton
class EnvironmentService:
    def __init__(self):
        """
        初始化环境服务类，用于管理测试环境的相关操作。
        其中参数的设置分为三个部分，base_path是在命令执行目录，对于同一个项目来说，其位置相同，故应该在初始化时设置；
        inject_dir是用于注入测试代码的目录，每次注入的位置不同，故应该在针对同一被测方法的测试前设置；
        test_file_name和test_code是测试代码的文件名和代码内容，故应该在每次测试前设置。
        """
        self._current_path = os.getcwd()
        self.base_path = None
        self.inject_dir = None
        self.test_file_name = None
        self.test_code = None
        self.ready_to_test = False
        self.lock = threading.Lock()  # 创建锁
        self.number = 1
        # Docker模式相关
        self.docker_mode = False
        self.container_info = None
        self.swebench_data = None  # 保存swebench数据用于创建测试容器

    @property
    def current_path(self):
        return self._current_path

    def set_base_path(self, base_path):
        self.base_path = base_path

    def set_inject_dir(self, inject_dir):
        self.inject_dir = inject_dir

    def get_inject_dir(self):
        return self.inject_dir

    def set_docker_mode(self, container_info, swebench_data: Dict[str, Any] = None):
        """设置Docker模式并保存容器信息"""
        self.docker_mode = True
        self.container_info = container_info
        if swebench_data:
            self.swebench_data = swebench_data
        logger.info(
            f"Docker mode enabled for container {container_info.container_name} (ID: {container_info.container_id})")

    def is_docker_mode(self):
        """检查是否在Docker模式下运行"""
        return self.docker_mode

    def set_swebench_data(self, swebench_data: Dict[str, Any]):
        """设置swebench数据"""
        self.swebench_data = swebench_data

    def set_test_infor(self, test_file_name, test_code):
        self.test_file_name = test_file_name
        self.test_code = test_code
        if self.test_file_name.endswith(".py"):
            self.test_file_name = self.test_file_name[:-3]

    @check_infor
    def test_code_inject(self):
        if self.docker_mode:
            return self._test_code_inject_docker()
        else:
            return self._test_code_inject_local()

    def _test_code_inject_local(self):
        """本地模式：直接写入测试文件"""
        inject_path = os.path.join(self.base_path, self.test_file_name + ".py")
        logger.info(f"Writing test to {inject_path}")
        try:
            with open(inject_path, "w") as f:
                f.write(self.test_code)
                self.ready_to_test = True
        except Exception as e:
            logger.error("Failed to inject test code to file: {inject_path}.", e)
            raise

    def _test_code_inject_docker(self):
        """Docker模式：在容器中写入测试文件"""
        if not self.container_info:
            raise Exception("Container info not set for Docker mode")

        from .docker_container_manager import get_docker_manager
        docker_manager = get_docker_manager()

        # 构建容器内的测试文件路径
        test_file_path = f"{self.base_path}/{self.test_file_name}.py"
        logger.info(f"Writing test to container path: {test_file_path}")

        try:
            # 使用heredoc在容器中创建测试文件
            heredoc_delimiter = "EOF_TEST_CODE_DELIMITER"
            command = f"cat <<'{heredoc_delimiter}' > {test_file_path}\n{self.test_code}\n{heredoc_delimiter}"

            result = docker_manager.execute_command(self.container_info, ["/bin/bash", "-c", command])

            if result["status"] == "success":
                self.ready_to_test = True
                logger.info(f"Successfully wrote test file to container: {test_file_path}")
            else:
                error_msg = result.get("error_message", "Unknown error")
                logger.error(f"Failed to inject test code to container file {test_file_path}: {error_msg}")
                raise Exception(f"Failed to inject test code to container: {error_msg}")

        except Exception as e:
            logger.error(f"Error injecting test code to container: {e}")
            raise

    def total_test_remove(self):
        """
        删除 src/test 目录下的所有测试用例。
        """
        if not self.base_path:
            raise Exception("base_path is not set. Please set it before removing tests.")

        target_dir = os.path.join(self.base_path, "src", "test")
        if os.path.exists(target_dir):
            try:
                subprocess.run("rm -rf test/*", shell=True, check=True, cwd=self.base_path)
                logger.info("[✓] 所有测试用例已从 src/test 中移除")
            except subprocess.CalledProcessError as e:
                raise RuntimeError(f"删除测试用例失败：{e}")
        else:
            logger.info("[!] src/test 目录不存在")

    @check_infor
    def test_code_remove(self):
        self.ready_to_test = False

        if self.docker_mode:
            return self._test_code_remove_docker()
        else:
            return self._test_code_remove_local()

    def _test_code_remove_local(self):
        """本地模式：删除测试文件"""
        inject_path = os.path.join(self.base_path, self.test_file_name + ".py")
        if os.path.exists(inject_path):
            os.remove(inject_path)
            return True
        return False

    def _test_code_remove_docker(self):
        """Docker模式：在容器中删除测试文件"""
        if not self.container_info:
            logger.warning("Container info not set for Docker mode, cannot remove test file")
            return False

        docker_manager = get_docker_manager()

        # 构建容器内的测试文件路径
        test_file_path = f"{self.base_path}/{self.test_file_name}.py"

        try:
            # 在容器中删除测试文件
            remove_cmd = f"rm -f {test_file_path}"
            result = docker_manager.execute_command(self.container_info, remove_cmd)

            if result["status"] == "success":
                logger.info(f"Successfully removed test file from container: {test_file_path}")
                return True
            else:
                logger.warning(
                    f"Failed to remove test file from container: {result.get('error_message', 'Unknown error')}")
                return False

        except Exception as e:
            logger.error(f"Error removing test file from container: {e}")
            return False

    def _get_venv_python_path(self):
        """获取虚拟环境中的Python可执行文件路径"""
        if self.docker_mode:
            # swebench 的 python 路径固定是这个
            return "/opt/miniconda3/envs/testbed/bin/python"

        if os.name == 'nt':  # Windows
            venv_python = os.path.join(self.base_path, ".venv", "Scripts", "python3.exe")
        else:  # Unix-like (Linux, macOS)
            venv_python = os.path.join(self.base_path, ".venv", "bin", "python3")

        if os.path.exists(venv_python):
            return venv_python
        else:
            raise Exception(f"Virtual environment not found at {venv_python}")

    def ensure_pytest_installed(self):
        """确保pytest已安装在虚拟环境中，如果未安装则自动安装"""
        if self.docker_mode:
            return self._ensure_pytest_installed_docker()
        else:
            return self._ensure_pytest_installed_local()

    def _ensure_pytest_installed_local(self):
        """本地模式：确保pytest已安装在虚拟环境中"""
        try:
            venv_python = self._get_venv_python_path()
        except Exception as e:
            logger.error(f"Cannot check pytest installation: {e}")
            raise Exception(f"Failed to locate virtual environment: {e}")

        # 检查pytest是否已安装
        try:
            check_command = [venv_python, "-m", "pytest", "--version"]
            result = subprocess.run(check_command, stdout=subprocess.PIPE,
                                    stderr=subprocess.PIPE, text=True, timeout=10)

            if result.returncode == 0:
                logger.info(f"Pytest already installed: {result.stdout.strip()}")
                return True
        except (subprocess.TimeoutExpired, Exception) as e:
            logger.warning(f"Failed to check pytest version: {e}")

        # pytest未安装，尝试安装
        logger.info("Pytest not found, attempting to install...")
        try:
            install_command = [venv_python, "-m", "pip", "install", "pytest"]
            result = subprocess.run(install_command, stdout=subprocess.PIPE,
                                    stderr=subprocess.PIPE, text=True, timeout=60)

            if result.returncode == 0:
                logger.info(f"Pytest installed successfully: {result.stdout.strip()}")

                # 验证安装成功
                verify_command = [venv_python, "-m", "pytest", "--version"]
                verify_result = subprocess.run(verify_command, stdout=subprocess.PIPE,
                                               stderr=subprocess.PIPE, text=True, timeout=10)

                if verify_result.returncode == 0:
                    logger.info(f"Pytest installation verified: {verify_result.stdout.strip()}")
                    return True
                else:
                    raise Exception(f"Pytest installation verification failed: {verify_result.stderr}")
            else:
                raise Exception(f"Pytest installation failed: {result.stderr}")

        except subprocess.TimeoutExpired:
            raise Exception("Pytest installation timed out")
        except Exception as e:
            logger.error(f"Failed to install pytest: {e}")
            raise Exception(f"Failed to install pytest: {e}")

    def _ensure_pytest_installed_docker(self):
        """Docker模式：确保pytest已安装在容器中"""
        if not self.container_info:
            raise Exception("Container info not set for Docker mode")

        from .docker_container_manager import get_docker_manager
        docker_manager = get_docker_manager()

        # 检查pytest是否已安装
        check_command = f"{self.container_info.python_executable} -m pip show pytest"
        result = docker_manager.execute_command(self.container_info, check_command)

        if result["status"] == "success":
            logger.info(f"Pytest already installed in container: {result['data']['stdout'].strip()}")
            return True

        # pytest未安装，尝试安装
        logger.info("Pytest not found in container, attempting to install...")
        install_command = f"{self.container_info.python_executable} -m pip install pytest"
        result = docker_manager.execute_command(self.container_info, install_command)

        if result["status"] == "success":
            logger.info(f"Pytest installed successfully in container: {result['data']['stdout'].strip()}")

            # 验证安装成功
            verify_command = f"{self.container_info.python_executable} -m pip show pytest"
            verify_result = docker_manager.execute_command(self.container_info, verify_command)

            if verify_result["status"] == "success":
                logger.info(f"Pytest installation verified in container: {verify_result['data']['stdout'].strip()}")
                return True
            else:
                raise Exception(
                    f"Pytest installation verification failed in container: {verify_result.get('error_message', 'Unknown error')}")
        else:
            raise Exception(f"Pytest installation failed in container: {result.get('error_message', 'Unknown error')}")

    @check_infor
    def execute_test(self, timeout=300):
        if not self.ready_to_test:
            raise Exception("Environment is not ready to run test.")

        logger.info(f"=============== START EXECUTE TEST ===============")

        if self.docker_mode:
            return self._execute_test_docker(timeout)
        else:
            return self._execute_test_local(timeout)

    def _execute_test_local(self, timeout=300):
        """本地模式：在虚拟环境中执行测试"""
        # 获取虚拟环境Python路径
        try:
            venv_python = self._get_venv_python_path()
        except Exception as e:
            logger.error(f"Failed to locate virtual environment: {e}")
            return False, str(e)

        # 构建测试文件路径
        test_file_path = os.path.join(self.base_path, self.test_file_name + ".py")
        test_command = [venv_python, "-m", "pytest", test_file_path, "-v", "--tb=short"]
        logger.info(f"execute command: {' '.join(test_command)}")

        try:
            # 使用传入的timeout参数
            logger.info(f"Running pytest in virtual environment with timeout {timeout}s...")
            result = subprocess.run(test_command, stdout=subprocess.PIPE,
                                    stderr=subprocess.PIPE, text=True, cwd=self.base_path, timeout=timeout)

            test_output = result.stdout
            test_error = result.stderr
            logger.info(f"Test execution completed. Return code: {result.returncode}")

            # Combine stdout and stderr for complete output information
            combined_output = {
                "stdout": test_output,
                "stderr": test_error,
                "return_code": result.returncode
            }

            # Handle pytest exit codes:
            # Exit code 0: All tests passed (bug is fixed)
            # Exit code 1: Some tests failed (bug is reproduced - this is expected)
            # Exit code 2+: Test collection/execution errors
            if result.returncode == 0:
                logger.info(
                    f"Pytest execution successful (all tests passed), stdout: {test_output}, stderr: {test_error}")
                return True, combined_output
            elif result.returncode == 1:
                logger.info(
                    f"Pytest execution with test failures (expected for bug reproduction), stdout: {test_output}, stderr: {test_error}")
                return True, combined_output  # Test failures are expected when reproducing bugs
            else:
                logger.info(
                    f"Pytest execution error (exit code {result.returncode}), stdout: {test_output}, stderr: {test_error}")
                return False, combined_output

        except subprocess.TimeoutExpired:
            # 超时处理
            timeout_msg = f"Time out: The process exceeded the {timeout}-second limit. Command: {' '.join(test_command)}"
            logger.error(f"Test execution timed out: {timeout_msg}")
            timeout_output = {
                "stdout": "",
                "stderr": timeout_msg,
                "return_code": -1
            }
            return False, timeout_output

        except Exception as e:
            # 其他异常
            error_msg = f"Error: {str(e)}"
            logger.error(f"Test execution error: {error_msg}")
            error_output = {
                "stdout": "",
                "stderr": error_msg,
                "return_code": -1
            }
            return False, error_output

    def _execute_test_docker(self, timeout=300):
        """Docker模式：在容器中执行测试"""
        if not self.container_info:
            raise Exception("Container info not set for Docker mode")

        docker_manager = get_docker_manager()

        # 构建测试文件路径（容器内路径）
        test_file_path = f"{self.base_path}/{self.test_file_name}.py"
        # 添加超时控制到pytest命令
        test_command = f"timeout {timeout} {self.container_info.python_executable} -m pytest {test_file_path} -v --tb=short"
        logger.info(f"execute command in container: {test_command}")

        try:
            logger.info(f"Running pytest in Docker container with timeout {timeout}s...")
            result = docker_manager.execute_command(self.container_info, test_command)
            logger.info(f"pytest result: {result}")

            if result["data"] is None:
                # exec_run 本身出错
                return False, {"stdout": "", "stderr": result["error_message"], "return_code": -1}

            return_code = result["data"]["return_code"]
            test_output = result["data"]["stdout"]
            test_error = result["data"].get("stderr", "")

            # 检查是否是超时情况
            if "timed out" in test_output or "timed out" in test_error:
                timeout_msg = f"Time out: The process exceeded the {timeout}-second limit in Docker container. Command: {test_command}"
                logger.error(f"Test execution timed out in container: {timeout_msg}")
                timeout_output = {
                    "stdout": None,
                    "stderr": timeout_msg,
                    "return_code": -1
                }
                return False, timeout_output

            logger.info(f"Test execution completed in container. Return code: {return_code}")

            # Combine stdout and stderr for complete output information
            combined_output = {
                "stdout": test_output,
                "stderr": test_error,
                "return_code": return_code
            }

            # Handle pytest exit codes:
            # Exit code 0: All tests passed (bug is fixed)
            # Exit code 1: Some tests failed (bug is reproduced - this is expected)
            # Exit code 2+: Test collection/execution errors
            if return_code == 0:
                logger.info(
                    f"Pytest execution successful (all tests passed) in container, stdout: {test_output}, stderr: {test_error}")
                return True, combined_output
            elif return_code == 1:
                logger.info(
                    f"Pytest execution with test failures (expected for bug reproduction) in container, stdout: {test_output}, stderr: {test_error}")
                return True, combined_output  # Test failures are expected when reproducing bugs
            else:
                logger.info(
                    f"Pytest execution error (exit code {return_code}) in container, stdout: {test_output}, stderr: {test_error}")
                return False, combined_output

        except Exception as e:
            # 其他异常
            error_msg = f"Error executing test in container: {str(e)}"
            logger.error(f"Test execution error in container: {error_msg}")
            error_output = {
                "stdout": "",
                "stderr": error_msg,
                "return_code": -1
            }
            return False, error_output

    def run_execute_test(
            self,
            test_code: str,
            test_file_name: str,
            timeout: int = 300,
            use_isolated_container: bool = True,
            image_name: Optional[str] = None
    ):
        logger.info(f"Running execute test for {test_file_name} with timeout {timeout}s")
        with self.lock:
            # 如果在Docker模式下，根据参数决定是否使用独立的测试容器
            if self.docker_mode:
                if use_isolated_container:
                    logger.info("Creating isolated container for test execution")
                    return self._run_execute_test_in_isolated_container(test_code, test_file_name, timeout, image_name)
                else:
                    # 在当前容器中执行测试（不创建新的隔离容器）
                    logger.info(f"Executing test in current container: {self.container_info.container_name}")
                    try:
                        # 确保pytest在容器中已安装
                        self.ensure_pytest_installed()
                        logger.info("Pytest availability confirmed in container")

                        # 执行测试
                        self.set_test_infor(test_file_name, test_code)
                        self.test_code_inject()
                        execute_result, execute_output = self.execute_test(timeout)
                        if not execute_result:
                            logger.info("Test execution failed, removing test code")
                            self.test_code_remove()
                            # 检查是否是超时情况
                            if execute_output.get("return_code") == -1 and "timeout" in execute_output.get("stderr",
                                                                                                           "").lower():
                                logger.info(
                                    f"Test execution timed out in container: {self.container_info.container_name}")
                                return {"result": "Timeout", "output": execute_output}
                            logger.info(f"Test execution failed in container: {self.container_info.container_name}")
                            return {"result": "Execute Error", "output": execute_output}
                        logger.info("Test execution successful, removing test code")
                        logger.info(
                            f"Test execution completed successfully in container: {self.container_info.container_name}")
                        self.test_code_remove()
                        return {"result": "Success", "output": execute_output}
                    except Exception as e:
                        logger.error(
                            f"Error executing test in current container {self.container_info.container_name}: {e}")
                        # 尝试清理测试代码
                        try:
                            self.test_code_remove()
                        except:
                            pass
                        raise
            else:
                logger.info("Executing test in local environment (non-Docker mode)")
                # 确保pytest已安装
                try:
                    self.ensure_pytest_installed()
                    logger.info("Pytest availability confirmed")
                except Exception as e:
                    logger.error(f"Failed to ensure pytest installation: {e}")
                    raise Exception(f"Cannot proceed without pytest: {e}")

                # 本地模式保持原有逻辑
                self.set_test_infor(test_file_name, test_code)
                self.test_code_inject()
                execute_result, execute_output = self.execute_test(timeout)
                if not execute_result:
                    logger.info("Test execution failed, removing test code")
                    self.test_code_remove()
                    # 检查是否是超时情况
                    if execute_output.get("return_code") == -1 and "timeout" in execute_output.get("stderr",
                                                                                                   "").lower():
                        return {"result": "Timeout", "output": execute_output}
                    return {"result": "Execute Error", "output": execute_output}
                logger.info("Test execution successful, removing test code")
                self.test_code_remove()
                return {"result": "Success", "output": execute_output}

    def create_isolated_test_container(self, image_name: Optional[str] = None):
        """
        创建一个独立的测试容器，用于后续的patch应用和测试执行
        返回容器信息，容器的生命周期由调用者管理
        """
        if not self.docker_mode:
            raise Exception("This method can only be used in Docker mode")

        if not self.swebench_data:
            raise Exception("SWE-Bench data not set for Docker mode")

        # 获取Docker管理器
        docker_manager = get_docker_manager()

        # 生成临时instance_id
        import uuid
        temp_instance_id = f"{self.swebench_data['instance_id']}_test_{uuid.uuid4().hex[:8]}"

        # 使用Docker管理器创建一个新的临时容器（直接启动镜像，不重新构建）
        logger.info(f"Creating isolated test container: {temp_instance_id}")

        # 直接启动已存在的镜像，而不是重新构建
        temp_container_info = docker_manager.start_container_from_existing_image(
            swebench_data=self.swebench_data,  # 使用原始的swebench_data
            run_id=f"test_run_{uuid.uuid4().hex[:8]}",
            container_key=temp_instance_id,
            image_name=image_name
        )

        logger.info(f"Created isolated test container: {temp_container_info.container_name} ({temp_instance_id})")
        return temp_container_info, temp_instance_id

    def apply_patch_in_isolated_container(self, patch_content: str, container_info=None):
        """
        在指定的容器中应用patch，如果未指定容器则在当前容器中应用
        """
        if not self.docker_mode:
            raise Exception("This method can only be used in Docker mode")

        # 如果提供了特定的容器信息，则使用它
        if container_info:
            target_container_info = container_info
            logger.info(f"Applying patch in specified container: {target_container_info.container_name}")
        else:
            # 否则使用当前环境服务的容器信息
            if not self.container_info:
                raise Exception("Container info not set for Docker mode")
            target_container_info = self.container_info
            logger.info(f"Applying patch in current container: {target_container_info.container_name}")

        # 获取Docker管理器
        docker_manager = get_docker_manager()

        # 在容器中应用patch
        applied, apply_message = docker_manager.apply_patch_in_container(target_container_info, patch_content)

        if applied:
            logger.info(f"Successfully applied patch in container: {target_container_info.container_name}")
        else:
            logger.error(f"Failed to apply patch in container: {target_container_info.container_name}")

        return applied, apply_message

    def _run_execute_test_in_isolated_container(
            self,
            test_code: str,
            test_file_name: str,
            timeout: int = 300,
            image_name: Optional[str] = None,
    ):
        """
        在独立的Docker容器中执行测试，避免影响主容器
        """
        # 输入验证
        if timeout <= 0 or timeout > 300:  # 最大5min
            raise ValueError(f"Invalid timeout value: {timeout}. Must be between 1 and 300 seconds")

        if not self.container_info:
            raise Exception("Container info not set for Docker mode")

        if not self.swebench_data:
            raise Exception("SWE-Bench data not set for Docker mode")

        # 获取Docker管理器
        docker_manager = get_docker_manager()

        # 保存原始容器信息
        original_container_info = self.container_info

        # 生成临时instance_id
        temp_instance_id = self._generate_test_instance_id()
        temp_container_info = None

        try:
            # 使用Docker管理器创建一个新的临时容器（直接启动镜像，不重新构建）
            logger.info(f"Creating isolated test container for instance: {temp_instance_id}")

            # 直接启动已存在的镜像，而不是重新构建
            temp_container_info = docker_manager.start_container_from_existing_image(
                swebench_data=self.swebench_data,  # 使用原始的swebench_data
                run_id=f"test_run_{temp_instance_id}",
                container_key=temp_instance_id,
                image_name=image_name
            )

            # 验证容器创建成功
            if not temp_container_info:
                raise Exception(f"Failed to create isolated test container for instance: {temp_instance_id}")

            # 验证容器健康状态
            if not self._is_container_healthy(temp_container_info, docker_manager):
                raise Exception(f"Created container {temp_container_info.container_name} is not healthy")

            # 更新环境服务的容器信息为临时容器
            self.container_info = temp_container_info
            logger.info(f"Using isolated test container: {temp_container_info.container_name}")

            # 确保pytest在容器中已安装
            try:
                self.ensure_pytest_installed()
                logger.info(f"Pytest availability confirmed in container: {temp_container_info.container_name}")
            except Exception as e:
                logger.error(
                    f"Failed to ensure pytest installation in container {temp_container_info.container_name}: {e}")
                # 立即清理容器以防止资源泄漏
                self._emergency_cleanup_container(docker_manager, temp_instance_id, temp_container_info)
                raise  # 重新抛出原始异常

            # 执行测试
            self.set_test_infor(test_file_name, test_code)
            self.test_code_inject()
            logger.info(f"Executing test {test_file_name} in isolated container: {temp_container_info.container_name}")
            execute_result, execute_output = self.execute_test(timeout)

            if not execute_result:
                logger.info(f"Test execution failed in isolated container: {temp_container_info.container_name}")
                self._ensure_test_cleanup()
                # 检查是否是超时情况
                if execute_output.get("return_code") == -1 and "timeout" in execute_output.get("stderr", "").lower():
                    logger.info(f"Test execution timed out in isolated container: {temp_container_info.container_name}")
                    return {"result": "Timeout", "output": execute_output}
                logger.info(f"Test execution error in isolated container: {temp_container_info.container_name}")
                return {"result": "Execute Error", "output": execute_output}

            logger.info(f"Test execution successful in isolated container: {temp_container_info.container_name}")
            self._ensure_test_cleanup()

            return {"result": "Success", "output": execute_output}

        finally:
            # 先清理临时容器（在temp_container_info还有效时）
            if temp_container_info:
                self._cleanup_isolated_container_with_retry(docker_manager, temp_instance_id, temp_container_info)

            # 然后恢复原始容器信息
            self.container_info = original_container_info

    def _generate_test_instance_id(self) -> str:
        """生成唯一的测试实例ID"""
        import uuid
        return f"{self.swebench_data['instance_id']}_test_{uuid.uuid4().hex[:8]}"

    def _is_container_healthy(self, container_info, docker_manager, max_attempts: int = 3) -> bool:
        """检查容器是否健康并响应命令"""
        for attempt in range(max_attempts):
            try:
                # 简单的健康检查：执行基本命令
                result = docker_manager.execute_command(container_info, "echo 'health_check'")

                if result["status"] == "success" and "health_check" in result.get("data", {}).get("stdout", ""):
                    logger.debug(
                        f"Container {container_info.container_name} health check passed on attempt {attempt + 1}")
                    return True
                else:
                    logger.warning(
                        f"Container {container_info.container_name} health check failed on attempt {attempt + 1}: {result}")

            except Exception as e:
                logger.warning(
                    f"Container {container_info.container_name} health check error on attempt {attempt + 1}: {e}")

            if attempt < max_attempts - 1:
                time.sleep(2 ** attempt)  # 指数退避：1s, 2s, 4s

        logger.error(f"Container {container_info.container_name} failed health check after {max_attempts} attempts")
        return False

    def _emergency_cleanup_container(self, docker_manager, temp_instance_id: str, temp_container_info) -> None:
        """紧急清理容器，用于pytest安装失败等情况"""
        try:
            logger.warning(f"Performing emergency cleanup of container: {temp_container_info.container_name}")
            docker_manager.cleanup_instance(temp_instance_id)
            logger.info(f"Emergency cleanup successful for container: {temp_container_info.container_name}")
        except Exception as cleanup_error:
            logger.error(
                f"Emergency cleanup failed for container {temp_container_info.container_name}: {cleanup_error}")

    def _cleanup_isolated_container_with_retry(self, docker_manager, temp_instance_id: str, temp_container_info,
                                               max_attempts: int = 3) -> None:
        """使用重试机制清理隔离容器"""
        for attempt in range(max_attempts):
            try:
                docker_manager.cleanup_instance(temp_instance_id)
                logger.info(f"Successfully cleaned up isolated test container: {temp_container_info.container_name}")
                return
            except Exception as e:
                if attempt == max_attempts - 1:
                    # 最后一次尝试失败，记录关键错误
                    logger.critical(
                        f"CRITICAL: Failed to cleanup container {temp_container_info.container_name} after {max_attempts} attempts: {e}")
                    logger.critical(
                        f"Container ID: {temp_container_info.container_id} may be leaked and need manual cleanup")
                else:
                    logger.warning(
                        f"Cleanup attempt {attempt + 1} failed for {temp_container_info.container_name}: {e}")
                    time.sleep(2 ** attempt)  # 指数退避：1s, 2s, 4s

    def _ensure_test_cleanup(self) -> None:
        """确保测试代码被清理，使用重试机制"""
        max_attempts = 3
        for attempt in range(max_attempts):
            try:
                if self.test_code_remove():
                    logger.debug("Test code successfully removed")
                    return
            except Exception as e:
                if attempt == max_attempts - 1:
                    logger.warning(f"Failed to remove test code after {max_attempts} attempts: {e}")
                else:
                    logger.debug(f"Test code removal attempt {attempt + 1} failed: {e}")

                    time.sleep(1)  # 短暂等待后重试

    def execute_test_via_harness(
            self,
            instance: Dict[str, Any],
            prediction_patch: str,
            run_id: str,
            timeout: int = 300,
            local_repo_path: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Execute test using SWT-bench harness.

        Args:
            instance: SWEbenchInstance dict with all instance data
            prediction_patch: Git diff format patch to apply
            run_id: Run identifier
            timeout: Timeout in seconds
            local_repo_path: Local repo path for Docker image build context

        Returns:
            {
                "status_map": {"test_foo": "PASSED", "test_bar": "FAILED", ...},
                "raw_output": "...",  # Complete stdout/stderr
                "log_file": "/path/to/test_output.txt",
                "found": bool,
            }
        """
        # 1. Create TestSpec
        test_spec = make_test_spec(instance)

        # 2. Set run_id, patch_id, test_directives and timeout on exec_spec
        test_spec.exec_spec.run_id = run_id
        test_spec.exec_spec.patch_id = hashlib.sha256(prediction_patch.encode()).hexdigest()[:22]
        test_spec.exec_spec.test_directives = get_test_directives(prediction_patch, test_spec.exec_spec.repo)
        test_spec.exec_spec.timeout = timeout
        test_spec.exec_spec.local_repo_path = local_repo_path

        # 2.5. Set patch_list to apply the prediction_patch (model-generated test)
        # This is the key fix: without this, eval.sh has no git apply step
        test_spec.exec_spec.patch_list = [prediction_patch]

        # 3. Run evaluation via harness
        try:
            instance_id, test_output_path = run_eval_exec_spec(
                exec_spec=test_spec.exec_spec,
                model_patch=prediction_patch,
                log_dir=None,
                build_mode="api",
            )
        except Exception as e:
            logger.error(f"run_eval_exec_spec failed: {e}\nStack trace:\n{traceback.format_exc()}")
            return {
                "status_map": {},
                "raw_output": f"Execution failed: {e}",
                "log_file": "",
                "found": False,
            }

        # 4. Get status map (test name -> PASSED/FAILED/ERROR)
        try:
            status_map, found = get_logs_eval(
                str(test_output_path),
                test_spec.exec_spec.repo,
                test_spec.exec_spec.exec_mode,
            )
        except Exception as e:
            logger.warning(f"get_logs_eval failed: {e}")
            status_map, found = {}, False

        # 5. Read raw output for detailed error information
        try:
            with open(test_output_path) as f:
                raw_output = f.read()
        except Exception as e:
            logger.warning(f"Failed to read test output file: {e}")
            raw_output = ""

        # 6. Extract clean test output from xtrace log
        clean_output = self.extract_test_output_from_log(str(test_output_path))
        if clean_output:
            raw_output = clean_output

        return {
            "status_map": status_map,
            "raw_output": raw_output,
            "log_file": str(test_output_path),
            "found": found,
        }

    def extract_test_output_from_log(self, test_output_path: str) -> str:
        """
        Extract clean test output from xtrace log file.

        Reads exec_spec.json to get test_command (start_marker), finds end_marker
        from eval.sh, then extracts output between markers in test_output.txt.

        Args:
            test_output_path: Path to test_output.txt

        Returns:
            Clean test output string, or empty string on error
        """
        import json

        test_output_path = Path(test_output_path)
        log_dir = test_output_path.parent

        # Step 1: Read exec_spec.json to get test_command
        exec_spec_path = log_dir / "exec_spec.json"
        if not exec_spec_path.exists():
            logger.warning(f"exec_spec.json not found at {exec_spec_path}")
            return ""

        try:
            with open(exec_spec_path) as f:
                exec_spec = json.load(f)
            test_command = exec_spec.get("test_command", "")
            if not test_command:
                logger.warning("test_command not found in exec_spec.json")
                return ""
        except Exception as e:
            logger.warning(f"Failed to read exec_spec.json: {e}")
            return ""

        # Step 2: Read eval.sh to find end_marker
        eval_sh_path = log_dir / "eval.sh"
        if not eval_sh_path.exists():
            logger.warning(f"eval.sh not found at {eval_sh_path}")
            return ""

        try:
            with open(eval_sh_path) as f:
                eval_sh_lines = f.readlines()
        except Exception as e:
            logger.warning(f"Failed to read eval.sh: {e}")
            return ""

        # Find end_marker: first non-empty line after test_command in eval.sh
        end_marker_command = None
        found_test_command = False
        for line in eval_sh_lines:
            stripped = line.strip()
            if not stripped or stripped.startswith("#!") or stripped.startswith("set "):
                continue
            if not found_test_command:
                if test_command == stripped:
                    found_test_command = True
                continue
            # This is the line after test_command
            end_marker_command = stripped
            break

        if not end_marker_command:
            logger.warning("Could not find end_marker in eval.sh")
            return ""

        # Step 3: Read test_output.txt and extract between markers
        try:
            with open(test_output_path) as f:
                output_lines = f.readlines()
        except Exception as e:
            logger.warning(f"Failed to read test_output.txt: {e}")
            return ""

        # Find start_marker and end_marker lines
        start_marker = f"+ {test_command}"
        end_marker = f"+ {end_marker_command}"

        # Special case: PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' is split
        # into two xtrace lines by bash, so we need to find the actual command line.
        # When test_command starts with this prefix, look for "+ bin/test ..." instead.
        if test_command.startswith("PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning'"):
            cmd_part = test_command.split("bin/test", 1)[-1].strip()
            fallback_marker = f"+ bin/test {cmd_part}"
        else:
            fallback_marker = None

        start_idx = None
        end_idx = None
        for i, line in enumerate(output_lines):
            if start_marker in line:
                start_idx = i
            # Handle multi-line xtrace case for PYTHONWARNINGS
            elif fallback_marker and fallback_marker in line:
                start_idx = i
            if start_idx is not None and end_marker in line:
                end_idx = i
                break

        if start_idx is None:
            logger.warning(f"start_marker not found in test_output.txt: {start_marker}")
            return ""

        if end_idx is None:
            logger.warning(f"end_marker not found in test_output.txt: {end_marker}")
            return ""

        # Extract lines between start and end, excluding xtrace prefixes
        clean_output = []
        for line in output_lines[start_idx + 1:end_idx]:
            if not line.startswith("+ "):
                clean_output.append(line)

        return "".join(clean_output)

    def apply_patch_via_harness(
            self,
            instance: Dict[str, Any],
            golden_patch: str,
            test_patch: str,
            run_id: str,
            timeout: int = 300,
            local_repo_path: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Apply a patch (golden code fix) and execute tests via SWT-bench harness.

        This is used for the "after patch" phase where we:
        1. Apply the golden patch (the actual bug fix)
        2. Run our generated test to verify it PASSES after the fix

        Args:
            instance: SWEbenchInstance dict
            golden_patch: The golden code patch (bug fix) to apply
            test_patch: The generated test patch to run
            run_id: Run identifier
            timeout: Timeout in seconds
            local_repo_path: Local repo path for Docker image build context

        Returns:
            {
                "status_map": {"test_foo": "PASSED", ...},
                "raw_output": "...",
                "log_file": "/path/to/test_output.txt",
                "found": bool,
            }
        """
        # 1. Create TestSpec
        test_spec = make_test_spec(instance)

        # 2. Create a modified ExecSpec with the golden patch and test patch
        exec_spec = test_spec.exec_spec
        exec_spec.patch_list = [golden_patch, test_patch]
        exec_spec.test_directives = get_test_directives(test_patch, exec_spec.repo)
        exec_spec.run_id = run_id
        exec_spec.local_repo_path = local_repo_path
        # Derive patch_id from golden_patch and test_patch combination
        exec_spec.patch_id = hashlib.sha256((golden_patch + test_patch).encode()).hexdigest()[:22]
        exec_spec.timeout = timeout

        # 3. Run evaluation via harness with empty model_patch since we're passing patches directly
        try:
            instance_id, test_output_path = run_eval_exec_spec(
                exec_spec=exec_spec,
                model_patch="",
                log_dir=None,
                build_mode="api",
            )
        except Exception as e:
            logger.error(f"run_eval_exec_spec failed: {e}\nStack trace:\n{traceback.format_exc()}")
            return {
                "status_map": {},
                "raw_output": f"Execution failed: {e}",
                "log_file": "",
                "found": False,
            }

        # 4. Get status map (test name -> PASSED/FAILED/ERROR)
        try:
            status_map, found = get_logs_eval(
                str(test_output_path),
                exec_spec.repo,
                exec_spec.exec_mode,
            )
        except Exception as e:
            logger.warning(f"get_logs_eval failed: {e}")
            status_map, found = {}, False

        # 5. Read raw output for detailed error information
        try:
            with open(test_output_path) as f:
                raw_output = f.read()
        except Exception as e:
            logger.warning(f"Failed to read test output file: {e}")
            raw_output = ""

        return {
            "status_map": status_map,
            "raw_output": raw_output,
            "log_file": str(test_output_path),
            "found": found,
        }
