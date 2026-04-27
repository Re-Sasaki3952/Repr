"""
In-memory knowledge graph store that loads data from msgpack files.
Replaces Neo4j dependency for simpler deployment.
"""

import os
from typing import Dict, List, Any, Optional

import msgpack


class Clazz:
    """Represents a class in the knowledge graph"""

    def __init__(
            self,
            name: str,
            full_qualified_name: str,
            absolute_path: str,
            start_line: int,
            end_line: int,
            content: List[str],
            class_type: str,
            parent_class: Optional[str],
    ):
        self.name = name
        self.full_qualified_name = full_qualified_name
        self.absolute_path = absolute_path
        self.start_line = start_line
        self.end_line = end_line
        self.content = content
        self.class_type = class_type
        self.parent_class = parent_class
        self.methods: List['Method'] = []
        self.constants: List['Variable'] = []


class Method:
    """Represents a method in the knowledge graph"""

    def __init__(
            self,
            name: str,
            full_qualified_name: str,
            absolute_path: str,
            start_line: int,
            end_line: int,
            content: List[str],
            params: List[Any],
            modifiers: List[str],
            signature: str,
            type: str,
    ):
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
    """Represents a variable in the knowledge graph"""

    def __init__(
            self,
            name: str,
            full_qualified_name: str,
            absolute_path: str,
            start_line: int,
            end_line: int,
            content: str,
            modifiers: List[str],
            data_type: Optional[str],
    ):
        self.name = name
        self.full_qualified_name = full_qualified_name
        self.absolute_path = absolute_path
        self.start_line = start_line
        self.end_line = end_line
        self.content = content
        self.modifiers = modifiers
        self.data_type = data_type


class InMemoryGraphStore:
    """
    In-memory knowledge graph store that loads data from msgpack files.
    Provides fast queries without Neo4j dependency.
    """

    def __init__(self, instance_id: str, base_path: str):
        """
        Initialize the in-memory graph store.

        Args:
            instance_id: The instance identifier (e.g., "django__django-12345")
            base_path: Path to the directory containing kg.msgpack
        """
        self.instance_id = instance_id
        self.base_path = base_path
        self.kg_path = os.path.join(base_path, "kg.msgpack")

        # Index dictionaries for fast lookups
        self.nodes: Dict[str, Any] = {}  # node_id -> node object
        self.class_by_name: Dict[str, List[Clazz]] = {}  # class_name -> list of Clazz
        self.method_by_name: Dict[str, List[Method]] = {}  # method_name -> list of Method
        self.var_by_name: Dict[str, List[Variable]] = {}  # var_name -> list of Variable
        self.nodes_by_file: Dict[str, List[str]] = {}  # file_path -> [node_ids]
        self.classes_by_file: Dict[str, List[str]] = {}  # file_path -> [class_names]
        self.has_method: Dict[str, List[str]] = {}  # class_name -> [method_names]
        self.has_variable: Dict[str, List[str]] = {}  # class_name -> [var_names]
        self.inherits: Dict[str, str] = {}  # class_name -> parent_class_name
        self.belongs_to: Dict[str, str] = {}  # method_name -> class_name
        self.calls: Dict[str, List[str]] = {}  # method_name -> [called_method_names]
        self.references: Dict[str, List[str]] = {}  # var_name -> [referenced_by_methods]

        # Load data
        self.load()

    def load(self) -> None:
        """Load knowledge graph from msgpack file"""
        if not os.path.exists(self.kg_path):
            raise FileNotFoundError(f"kg.msgpack not found at {self.kg_path}")

        with open(self.kg_path, 'rb') as f:
            data = msgpack.unpackb(f.read(), raw=False)

        self._load_nodes_from_structure(data)
        # Note: _load_relations_from_tags would be called here if tags were needed

    def _load_nodes_from_structure(self, structure: Dict[str, Any]) -> None:
        """
        Load nodes from the structure dictionary.

        Args:
            structure: The unpacked kg.msgpack data
        """
        for project_name, files in structure.items():
            self._traverse_and_load(project_name, files)

    def _traverse_and_load(self, parent_path: str, node: Dict[str, Any]) -> None:
        """
        Recursively traverse the nested structure and load file nodes.

        Args:
            parent_path: The accumulated path from the root to current location
            node: The current dict node being traversed
        """
        for name, value in node.items():
            current_path = f"{parent_path}/{name}" if parent_path else name

            if value is None:
                # Non-Python file, skip
                continue

            if isinstance(value, dict):
                # Check if this is a file node (has classes/functions/variables keys)
                # or a directory node (nested structure)
                if self._is_file_node(value):
                    self._load_file_node(current_path, value)
                else:
                    # It's a directory node, recurse into it
                    self._traverse_and_load(current_path, value)
            else:
                # Unexpected type, skip
                continue

    def _is_file_node(self, node: Dict[str, Any]) -> bool:
        """
        Check if a dict node is a file node (has code data) vs a directory node.

        A valid file node must have:
        - classes: list (or not present)
        - functions: list (or not present)
        - variables: list (or not present)
        - text: list of strings (or not present)

        If any of classes/functions/variables is a dict instead of a list,
        this is a directory node, not a file node.

        Args:
            node: The dict to check

        Returns:
            True if this is a file node with code data
        """
        # Check if any relevant keys exist
        if not any(k in node for k in ["classes", "functions", "variables", "text"]):
            return False

        # Verify types - if any is a dict (not a list), it's a directory
        for key in ["classes", "functions", "variables"]:
            if key in node:
                value = node[key]
                if value is not None and not isinstance(value, list):
                    return False  # Not a valid file node

        # Special handling for text: must be a list of strings
        if "text" in node:
            text_value = node["text"]
            if text_value is not None:
                if not isinstance(text_value, list):
                    return False
                # text should be a list of strings
                if text_value and not isinstance(text_value[0], str):
                    return False

        return True

    def _load_file_node(self, file_path: str, file_data: Dict[str, Any]) -> None:
        """
        Load all entities from a file node.

        Args:
            file_path: The full path to the file
            file_data: The file data dict containing classes, functions, variables
        """
        # Process classes
        classes = file_data.get("classes", [])
        for class_data in classes:
            clazz = self._add_class(class_data)
            # Process methods within class
            for method_data in class_data.get("methods", []):
                method = self._add_method(method_data, clazz.name)
                self.has_method.setdefault(clazz.name, []).append(method.name)
                self.belongs_to[method.name] = clazz.name
            # Process constants within class
            for const_data in class_data.get("constants", []):
                var = self._add_variable(const_data)
                self.has_variable.setdefault(clazz.name, []).append(var.name)
                self.references.setdefault(var.name, []).append(clazz.name)

        # Process standalone functions
        functions = file_data.get("functions", [])
        for func_data in functions:
            method = self._add_method(func_data, None)
            self.nodes_by_file.setdefault(file_path, []).append(method.full_qualified_name)

        # Process standalone variables
        variables = file_data.get("variables", [])
        for var_data in variables:
            var = self._add_variable(var_data)
            self.nodes_by_file.setdefault(file_path, []).append(var.full_qualified_name)

    def _add_class(self, class_data: Dict[str, Any]) -> Clazz:
        """
        Add a class node to the store.

        Args:
            class_data: Class data dictionary

        Returns:
            The created Clazz object
        """
        clazz = Clazz(
            name=class_data["name"],
            full_qualified_name=class_data["full_qualified_name"],
            absolute_path=class_data["absolute_path"],
            start_line=class_data["start_line"],
            end_line=class_data["end_line"],
            content=class_data["content"],
            class_type=class_data.get("class_type", "normal"),
            parent_class=class_data.get("parent_class"),
        )

        node_id = clazz.full_qualified_name
        self.nodes[node_id] = clazz
        self.class_by_name.setdefault(clazz.name, []).append(clazz)
        self.inherits[clazz.name] = clazz.parent_class

        # Update file-based indices
        self.nodes_by_file.setdefault(clazz.absolute_path, []).append(node_id)
        self.classes_by_file.setdefault(clazz.absolute_path, []).append(clazz.name)

        return clazz

    def _add_method(self, method_data: Dict[str, Any], class_name: Optional[str]) -> Method:
        """
        Add a method node to the store.

        Args:
            method_data: Method data dictionary
            class_name: Name of the class this method belongs to (None for standalone)

        Returns:
            The created Method object
        """
        method = Method(
            name=method_data["name"],
            full_qualified_name=method_data["full_qualified_name"],
            absolute_path=method_data["absolute_path"],
            start_line=method_data["start_line"],
            end_line=method_data["end_line"],
            content=method_data["content"],
            params=method_data.get("params", []),
            modifiers=method_data.get("modifiers", []),
            signature=method_data.get("signature", ""),
            type=method_data.get("type", "method"),
        )

        node_id = method.full_qualified_name
        self.nodes[node_id] = method
        self.method_by_name.setdefault(method.name, []).append(method)

        if class_name:
            self.belongs_to[method.name] = class_name

        return method

    def _add_variable(self, var_data: Dict[str, Any]) -> Variable:
        """
        Add a variable node to the store.

        Args:
            var_data: Variable data dictionary

        Returns:
            The created Variable object
        """
        var = Variable(
            name=var_data["name"],
            full_qualified_name=var_data["full_qualified_name"],
            absolute_path=var_data["absolute_path"],
            start_line=var_data["start_line"],
            end_line=var_data["end_line"],
            content=var_data.get("content", ""),
            modifiers=var_data.get("modifiers", []),
            data_type=var_data.get("data_type"),
        )

        node_id = var.full_qualified_name
        self.nodes[node_id] = var
        self.var_by_name.setdefault(var.name, []).append(var)

        return var

    # ==================== Query Methods ====================

    def search_method_fuzzy(self, name: str, max_results: int = 10) -> List[Method]:
        """
        Fuzzy search for methods by name.
        O(1) lookup via method_by_name index.

        Args:
            name: Method name to search for
            max_results: Maximum number of results to return

        Returns:
            List of matching Method objects
        """
        if name in self.method_by_name:
            return self.method_by_name[name][:max_results]
        return []

    def get_relevant_entities(self, file: str, fqn: str) -> Dict[str, List[Any]]:
        """
        Get relevant entities based on file and fully qualified name.
        Traverses relationships to find related classes, methods, and variables.

        Args:
            file: File path
            fqn: Fully qualified name

        Returns:
            Dictionary with keys BELONGS_TO, CALLS, HAS_METHOD, HAS_VARIABLE, INHERITS, REFERENCES
        """
        result = {
            "BELONGS_TO": [],
            "CALLS": [],
            "HAS_METHOD": [],
            "HAS_VARIABLE": [],
            "INHERITS": [],
            "REFERENCES": []
        }

        node = self.nodes.get(fqn)
        if not node:
            return result

        # BELONGS_TO - what does this node belong to?
        if fqn in self.belongs_to:
            parent_name = self.belongs_to[fqn]
            for node_id, n in self.nodes.items():
                if hasattr(n, 'name') and n.name == parent_name:
                    result["BELONGS_TO"].append({
                        "name": n.name,
                        "full_qualified_name": getattr(n, 'full_qualified_name', n.name),
                        "absolute_path": getattr(n, 'absolute_path', ''),
                        "start_line": getattr(n, 'start_line', 0),
                        "end_line": getattr(n, 'end_line', 0),
                    })
                    break

        # CALLS - what does this method call?
        if fqn in self.calls:
            for called_name in self.calls[fqn]:
                for node_id, n in self.nodes.items():
                    if hasattr(n, 'name') and n.name == called_name:
                        result["CALLS"].append({
                            "name": n.name,
                            "full_qualified_name": getattr(n, 'full_qualified_name', n.name),
                        })
                        break

        # HAS_METHOD - if this is a class, what methods does it have?
        if isinstance(node, Clazz) and node.name in self.has_method:
            for method_name in self.has_method[node.name]:
                for node_id, n in self.nodes.items():
                    if isinstance(n, Method) and n.name == method_name:
                        result["HAS_METHOD"].append({
                            "name": n.name,
                            "full_qualified_name": n.full_qualified_name,
                            "params": n.params,
                            "modifiers": n.modifiers,
                            "signature": n.signature,
                            "type": n.type,
                        })
                        break

        # HAS_VARIABLE - if this is a class, what variables does it have?
        if isinstance(node, Clazz) and node.name in self.has_variable:
            for var_name in self.has_variable[node.name]:
                for node_id, n in self.nodes.items():
                    if isinstance(n, Variable) and n.name == var_name:
                        result["HAS_VARIABLE"].append({
                            "name": n.name,
                            "full_qualified_name": n.full_qualified_name,
                            "data_type": n.data_type,
                        })
                        break

        # INHERITS - if this is a class, what does it inherit?
        if isinstance(node, Clazz) and node.name in self.inherits:
            parent_name = self.inherits[node.name]
            if parent_name:
                for node_id, n in self.nodes.items():
                    if isinstance(n, Clazz) and n.name == parent_name:
                        result["INHERITS"].append({
                            "name": n.name,
                            "full_qualified_name": n.full_qualified_name,
                        })
                        break

        # REFERENCES - what does this entity reference?
        if fqn in self.references:
            for ref_name in self.references[fqn]:
                for node_id, n in self.nodes.items():
                    if hasattr(n, 'name') and n.name == ref_name:
                        result["REFERENCES"].append({
                            "name": n.name,
                            "full_qualified_name": getattr(n, 'full_qualified_name', n.name),
                        })
                        break

        return result

    def read_all_classes_and_methods(self, file: str) -> tuple:
        """
        Get all classes and methods for a given file.

        Args:
            file: File path

        Returns:
            Tuple of (list of Clazz objects, list of Method objects)
        """
        classes = []
        methods = []

        if file not in self.nodes_by_file:
            return classes, methods

        for node_id in self.nodes_by_file[file]:
            if node_id in self.nodes:
                node = self.nodes[node_id]
                if isinstance(node, Clazz):
                    classes.append(node)
                elif isinstance(node, Method):
                    methods.append(node)

        return classes, methods

    def search_constructor_in_clazz(self, name: str) -> List[Method]:
        """
        Search for __init__ method in a class.

        Args:
            name: Class name

        Returns:
            List of __init__ Method objects (usually one per class)
        """
        results = []
        if name not in self.class_by_name:
            return results

        clazz_list = self.class_by_name[name]
        for clazz in clazz_list:
            if clazz.name in self.has_method:
                # has_method stores method names, not full qualified names
                for method_name in self.has_method[clazz.name]:
                    # Look up methods by name and find those that belong to this class
                    for node in self.method_by_name.get(method_name, []):
                        if isinstance(node, Method) and node.type == "constructor":
                            results.append(node)

        return results

    def search_methods_by_class_and_name(
            self, class_name: str, method_name: str
    ) -> List[Method]:
        """
        Search for methods within a specific class by name.

        Args:
            class_name: Name of the class
            method_name: Name of the method

        Returns:
            List of matching Method objects
        """
        results = []

        if class_name not in self.class_by_name:
            return results

        if class_name not in self.has_method:
            return results

        for m_name in self.has_method[class_name]:
            if m_name == method_name and m_name in self.method_by_name:
                results.extend(self.method_by_name[m_name])

        return results

    def search_variable_query(self, file: str, variable_name: str) -> List[Variable]:
        """
        Search for variables by name in a specific file.

        Args:
            file: File path
            variable_name: Name of the variable

        Returns:
            List of matching Variable objects
        """
        results = []

        if file not in self.nodes_by_file:
            return results

        for node_id in self.nodes_by_file[file]:
            if node_id in self.nodes:
                node = self.nodes[node_id]
                if isinstance(node, Variable) and node.name == variable_name:
                    results.append(node)

        return results

    def search_field_variables_of_class(self, class_name: str) -> List[Variable]:
        """
        Get all field variables (attributes) of a class.

        Args:
            class_name: Name of the class

        Returns:
            List of Variable objects that are fields of the class
        """
        results = []

        if class_name not in self.has_variable:
            return results

        for var_name in self.has_variable[class_name]:
            if var_name in self.var_by_name:
                results.extend(self.var_by_name[var_name])

        return results

    def search_file_by_keyword(
            self, keyword: str, max_results: int = 50
    ) -> List[Any]:
        """
        Search for files containing a keyword in their content.

        Args:
            keyword: Keyword to search for
            max_results: Maximum number of results

        Returns:
            List of file paths containing the keyword
        """
        results = []

        for node_id, node in self.nodes.items():
            if isinstance(node, (Clazz, Method, Variable)):
                # Search in content
                content = getattr(node, 'content', [])
                if isinstance(content, list):
                    content_str = ' '.join(content)
                else:
                    content_str = str(content)

                if keyword.lower() in content_str.lower():
                    if node.absolute_path not in results:
                        results.append(node.absolute_path)

        return results[:max_results]

    def search_method_accurately(
            self, absolute_path: str, full_qualified_name: str = None
    ) -> List[Method]:
        """
        Accurately search for methods by path and optionally fully qualified name.

        Args:
            absolute_path: Absolute path to the file
            full_qualified_name: Full qualified name of the method (optional)

        Returns:
            List of matching Method objects
        """
        results = []
        if absolute_path not in self.nodes_by_file:
            return results

        for node_id in self.nodes_by_file[absolute_path]:
            if node_id in self.nodes:
                node = self.nodes[node_id]
                if isinstance(node, Method):
                    if full_qualified_name is None or full_qualified_name in node.full_qualified_name:
                        results.append(node)

        return results
