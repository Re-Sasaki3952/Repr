from typing import List, Any, Dict

from .knowledge_graph.in_memory_store import InMemoryGraphStore
from .logging_manager import LoggerManager

logger = LoggerManager().logger


class Clazz:
    def __init__(self,
                 name,
                 full_qualified_name,
                 absolute_path,
                 start_line,
                 end_line, content,
                 class_type,
                 parent_classes):
        self.name = name
        self.full_qualified_name = full_qualified_name
        self.absolute_path = absolute_path
        self.start_line = start_line
        self.end_line = end_line
        self.content = content
        self.class_type = class_type
        self.parent_class = parent_classes


class Method:
    def __init__(self,
                 name,
                 full_qualified_name,
                 absolute_path, start_line,
                 end_line,
                 content,
                 params,
                 modifiers,
                 signature, type):
        self.name = name
        self.full_qualified_name = full_qualified_name
        self.absolute_path = absolute_path
        self.start_line = start_line
        self.end_line = end_line
        self.content = content
        self.params = params
        self.modifiers = modifiers
        self.signature = signature
        self.type = type


class Variable:
    def __init__(self,
                 name,
                 full_qualified_name,
                 absolute_path,
                 start_line,
                 end_line,
                 content,
                 modifiers,
                 data_type):
        self.name = name
        self.full_qualified_name = full_qualified_name
        self.absolute_path = absolute_path
        self.start_line = start_line
        self.end_line = end_line
        self.content = content
        self.modifiers = modifiers
        self.data_type = data_type


def singleton(cls):
    instances = {}

    def get_instance(*args, **kwargs):
        if cls not in instances:  # 如果实例不存在
            instances[cls] = cls(*args, **kwargs)  # 创建并保存实例
        return instances[cls]

    return get_instance


@singleton
class GraphRetriever:

    def __init__(self):
        # uri, user, password are kept for backward compatibility but ignored
        self._store: InMemoryGraphStore = None
        self.focal_method_id = -1

    def load(self, instance_id: str, base_path: str) -> None:
        """
        Load knowledge graph from msgpack files.

        Args:
            instance_id: The instance identifier (e.g., "django__django-12345")
            base_path: Path to the directory containing kg.msgpack
        """
        self._store = InMemoryGraphStore(instance_id, base_path)
        logger.info(f"Loaded knowledge graph for {instance_id} from {base_path}")

    def change_focal_method_id(self, focal_method_id):
        self.focal_method_id = focal_method_id

    def search_method_accurately(self, absolute_path: str, full_qualified_name: str = None) -> List[Any]:
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return []
        return self._store.search_method_accurately(absolute_path, full_qualified_name)

    def search_method_fuzzy(self, name: str, max_results: int = 30) -> List[Method]:
        """
        模糊查找 Method 节点
        """
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return []
        return self._store.search_method_fuzzy(name, max_results)

    def get_relevant_entities(self, file: str, full_qualified_name: str) -> dict:
        """
        查找与目标实体相关的所有关系节点

        Args:
            file: 目标实体的绝对路径（对应节点的 absolute_path 属性）
            full_qualified_name: 目标实体的全限定名（如 'MyClass.my_method'）

        Returns:
            Dict[str, List[dict]]: 包含六类关系的字典，键为关系类型，值为相关节点属性字典列表
        """
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return {rt: [] for rt in (
                "BELONGS_TO", "CALLS", "HAS_METHOD",
                "HAS_VARIABLE", "INHERITS", "REFERENCES"
            )}
        return self._store.get_relevant_entities(file, full_qualified_name)

    def read_all_classes_and_methods(self, file):
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return [], []
        return self._store.read_all_classes_and_methods(file)

    def search_constructor_in_clazz(self, name: str) -> List[Method]:
        """
        根据类名查找对应的构造函数

        Args:
            name: 目标类名（精确匹配）

        Returns:
            List[Method]: 匹配到的构造函数对象列表（通常每个类只有一个构造函数）
        """
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return []
        return self._store.search_constructor_in_clazz(name)

    def search_methods_by_class_and_name(self, class_name: str, method_name: str) -> List[Method]:
        """
        根据类名和方法名查找方法

        Args:
            class_name: 目标类名
            method_name: 目标方法名

        Returns:
            List[Method]: 匹配到的方法对象列表
        """
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return []
        return self._store.search_methods_by_class_and_name(class_name, method_name)

    def search_variable_query(self, file: str, variable_name: str) -> List[Any]:
        """
        查询与所给方法距离最近的 Variable 节点。

        :param file: path of the file
        :param variable_name: Variable 节点的 name 属性
        :return: 包含 Variable 节点和距离的列表，按距离升序排列
        """
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return []
        return self._store.search_variable_query(file, variable_name)

    def search_field_variables_of_class(self, name: str) -> List[Variable]:
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return []
        return self._store.search_field_variables_of_class(name)

    def search_file_by_keyword(self, keyword, max_results: int = 30):
        if self._store is None:
            logger.warning("Knowledge graph not loaded. Call load() first.")
            return []
        return self._store.search_file_by_keyword(keyword, max_results)
