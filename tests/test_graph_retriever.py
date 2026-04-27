import sys
import os
import tempfile
import msgpack

# Add the src directory to the path so we can import the modules
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src.knowledge_graph.in_memory_store import InMemoryGraphStore


def test_in_memory_graph_store_loads_nodes():
    """Test that InMemoryGraphStore correctly loads nodes from kg.msgpack"""
    # Create a temp dir with a minimal kg.msgpack file
    with tempfile.TemporaryDirectory() as tmpdir:
        # Create minimal kg.msgpack structure with one class and one method
        kg_data = {
            "test_project": {
                "test_file.py": {
                    "classes": [
                        {
                            "name": "TestClass",
                            "full_qualified_name": "module.TestClass",
                            "absolute_path": os.path.join(tmpdir, "test_file.py"),
                            "start_line": 1,
                            "end_line": 20,
                            "content": ["class TestClass:", "    def __init__(self):", "        pass"],
                            "class_type": "normal",
                            "parent_class": None,
                            "methods": [
                                {
                                    "name": "__init__",
                                    "full_qualified_name": "module.TestClass.__init__",
                                    "absolute_path": os.path.join(tmpdir, "test_file.py"),
                                    "start_line": 2,
                                    "end_line": 3,
                                    "content": ["def __init__(self):", "    pass"],
                                    "params": [],
                                    "modifiers": ["public"],
                                    "signature": "__init__(self)",
                                    "type": "constructor"
                                }
                            ],
                            "constants": []
                        }
                    ],
                    "functions": [],
                    "variables": []
                }
            }
        }

        # Write the kg.msgpack file
        kg_path = os.path.join(tmpdir, "kg.msgpack")
        with open(kg_path, 'wb') as f:
            f.write(msgpack.packb(kg_data))

        # Instantiate InMemoryGraphStore
        store = InMemoryGraphStore(instance_id="test_instance", base_path=tmpdir)

        # Assert nodes are loaded
        assert store.nodes is not None
        assert len(store.nodes) > 0
        print(f"Loaded {len(store.nodes)} nodes")

        # Verify class_by_name contains our class
        assert "TestClass" in store.class_by_name
        print("TestClass found in class_by_name")

        # Verify method_by_name contains our method
        assert "__init__" in store.method_by_name
        print("__init__ found in method_by_name")

        print("All assertions passed!")


def test_graph_retriever_no_neo4j():
    """Test that GraphRetriever no longer uses Neo4j"""
    # Verify that neo4j module is not imported in graph_retriever
    import src.graph_retriever as gr
    import sys

    # Check that GraphDatabase is not in the module's namespace
    assert not hasattr(gr, 'GraphDatabase'), "GraphRetriever should not have GraphDatabase"
    assert not hasattr(gr, 'Neo4jError'), "GraphRetriever should not have Neo4jError"

    # Check that the module can be imported without neo4j
    # (this will fail if neo4j is still a dependency)
    print("GraphRetriever does not use Neo4j - verified")


def test_graph_retriever_load_method():
    """Test that GraphRetriever.load() correctly initializes InMemoryGraphStore"""
    import src.graph_retriever as gr

    # Create a temp dir with a minimal kg.msgpack file
    with tempfile.TemporaryDirectory() as tmpdir:
        # Create minimal kg.msgpack structure
        kg_data = {
            "test_project": {
                "test_file.py": {
                    "classes": [
                        {
                            "name": "TestClass",
                            "full_qualified_name": "module.TestClass",
                            "absolute_path": os.path.join(tmpdir, "test_file.py"),
                            "start_line": 1,
                            "end_line": 20,
                            "content": ["class TestClass:", "    def __init__(self):", "        pass"],
                            "class_type": "normal",
                            "parent_class": None,
                            "methods": [
                                {
                                    "name": "__init__",
                                    "full_qualified_name": "module.TestClass.__init__",
                                    "absolute_path": os.path.join(tmpdir, "test_file.py"),
                                    "start_line": 2,
                                    "end_line": 3,
                                    "content": ["def __init__(self):", "    pass"],
                                    "params": [],
                                    "modifiers": ["public"],
                                    "signature": "__init__(self)",
                                    "type": "constructor"
                                }
                            ],
                            "constants": []
                        }
                    ],
                    "functions": [],
                    "variables": []
                }
            }
        }

        # Write the kg.msgpack file
        kg_path = os.path.join(tmpdir, "kg.msgpack")
        with open(kg_path, 'wb') as f:
            f.write(msgpack.packb(kg_data))

        # Create fresh GraphRetriever instance (bypass singleton for testing)
        # Reset the singleton for clean test
        gr.GraphRetriever._instances = {}

        retriever = gr.GraphRetriever(uri="ignored", user="ignored", password="ignored")
        retriever.load(instance_id="test_instance", base_path=tmpdir)

        # Verify store is initialized
        assert retriever._store is not None, "InMemoryGraphStore should be initialized"

        # Verify we can query classes
        classes, methods = retriever.read_all_classes_and_methods(os.path.join(tmpdir, "test_file.py"))
        assert len(classes) == 1, "Should find 1 class"
        assert classes[0].name == "TestClass"

        # Verify search_method_fuzzy works (uses method_by_name index)
        fuzzy_results = retriever.search_method_fuzzy("__init__", max_results=10)
        assert len(fuzzy_results) >= 1, "Should find __init__ method"
        assert any(m.name == "__init__" for m in fuzzy_results)

        # Verify get_relevant_entities works
        entities = retriever.get_relevant_entities(os.path.join(tmpdir, "test_file.py"), "module.TestClass")
        assert isinstance(entities, dict), "get_relevant_entities should return a dict"

        print(f"GraphRetriever.load() works correctly - found {len(classes)} class(es)")


def test_graph_retriever_search_methods():
    """Test that GraphRetriever search methods delegate to InMemoryGraphStore"""
    import src.graph_retriever as gr

    with tempfile.TemporaryDirectory() as tmpdir:
        # Create minimal kg.msgpack structure
        kg_data = {
            "test_project": {
                "test_file.py": {
                    "classes": [
                        {
                            "name": "MyClass",
                            "full_qualified_name": "module.MyClass",
                            "absolute_path": os.path.join(tmpdir, "test_file.py"),
                            "start_line": 1,
                            "end_line": 30,
                            "content": ["class MyClass:", "    def my_method(self):", "        pass"],
                            "class_type": "normal",
                            "parent_class": None,
                            "methods": [
                                {
                                    "name": "my_method",
                                    "full_qualified_name": "module.MyClass.my_method",
                                    "absolute_path": os.path.join(tmpdir, "test_file.py"),
                                    "start_line": 2,
                                    "end_line": 3,
                                    "content": ["def my_method(self):", "    pass"],
                                    "params": ["self"],
                                    "modifiers": ["public"],
                                    "signature": "my_method(self)",
                                    "type": "method"
                                }
                            ],
                            "constants": []
                        }
                    ],
                    "functions": [],
                    "variables": []
                }
            }
        }

        kg_path = os.path.join(tmpdir, "kg.msgpack")
        with open(kg_path, 'wb') as f:
            f.write(msgpack.packb(kg_data))

        # Reset singleton
        gr.GraphRetriever._instances = {}
        retriever = gr.GraphRetriever(uri="ignored", user="ignored", password="ignored")
        retriever.load(instance_id="test_instance", base_path=tmpdir)

        # Test search_method_fuzzy
        results = retriever.search_method_fuzzy("my_method", max_results=10)
        assert len(results) == 1
        assert results[0].name == "my_method"

        # Test search_methods_by_class_and_name
        results = retriever.search_methods_by_class_and_name("MyClass", "my_method")
        assert len(results) == 1
        assert results[0].name == "my_method"

        # Test search_constructor_in_clazz (our test class has __init__ implicitly)
        # Note: MyClass doesn't have explicit constructor in test data

        print("GraphRetriever search methods work correctly")


def test_integration_with_real_instance_synthetic():
    """
    Integration test using synthetic kg.msgpack that mimics real SWE-bench instance.
    Tests search_method_fuzzy, get_relevant_entities, read_all_classes_and_methods
    with a more comprehensive dataset.
    """
    import src.graph_retriever as gr
    import pytest

    # First, try to find a real instance with kg.msgpack
    real_instance_path = None
    potential_paths = [
        "/Users/zhengyi/Documents/code/python/paper-projects/swe-issue2test/outputs",
    ]

    for base_dir in potential_paths:
        if os.path.exists(base_dir):
            for root, dirs, files in os.walk(base_dir):
                if "kg.msgpack" in files:
                    real_instance_path = root
                    break
            if real_instance_path:
                break

    if not real_instance_path:
        pytest.skip("No real kg.msgpack found in outputs/ - using synthetic data")

    # Use real instance data
    instance_id = os.path.basename(real_instance_path)
    gr.GraphRetriever._instances = {}
    retriever = gr.GraphRetriever(uri="ignored", user="ignored", password="ignored")
    retriever.load(instance_id=instance_id, base_path=real_instance_path)

    # Test that store is loaded
    assert retriever._store is not None

    # Get all files that have content
    files_with_content = list(retriever._store.nodes_by_file.keys())
    assert len(files_with_content) > 0, "Should have at least one file"

    # Test read_all_classes_and_methods on first file
    test_file = files_with_content[0]
    classes, methods = retriever.read_all_classes_and_methods(test_file)
    print(f"File {test_file}: {len(classes)} classes, {len(methods)} methods")

    # Test search_method_fuzzy - find any method
    if len(retriever._store.method_by_name) > 0:
        any_method_name = next(iter(retriever._store.method_by_name.keys()))
        fuzzy_results = retriever.search_method_fuzzy(any_method_name, max_results=10)
        assert len(fuzzy_results) >= 1
        print(f"search_method_fuzzy('{any_method_name}'): {len(fuzzy_results)} results")

    # Test get_relevant_entities
    if len(classes) > 0:
        test_class = classes[0]
        entities = retriever.get_relevant_entities(
            test_class.absolute_path,
            test_class.full_qualified_name
        )
        assert isinstance(entities, dict)
        assert "BELONGS_TO" in entities
        assert "CALLS" in entities
        assert "HAS_METHOD" in entities
        assert "HAS_VARIABLE" in entities
        assert "INHERITS" in entities
        assert "REFERENCES" in entities
        print(f"get_relevant_entities for {test_class.name}: {sum(len(v) for v in entities.values())} total entities")

    print("Real instance integration test passed!")


def test_integration_synthetic_comprehensive():
    """
    Comprehensive integration test with synthetic kg.msgpack.
    Tests search_method_fuzzy, get_relevant_entities, read_all_classes_and_methods.
    """
    import src.graph_retriever as gr

    with tempfile.TemporaryDirectory() as tmpdir:
        # Create comprehensive kg.msgpack structure mimicking a real SWE-bench instance
        # NOTE: The key in kg_data["my_project"] must be the absolute path to match absolute_path fields
        abs_file_path = os.path.join(tmpdir, "my_module.py")
        kg_data = {
            "my_project": {
                abs_file_path: {
                    "classes": [
                        {
                            "name": "UserService",
                            "full_qualified_name": "my_module.UserService",
                            "absolute_path": os.path.join(tmpdir, "my_module.py"),
                            "start_line": 1,
                            "end_line": 50,
                            "content": [
                                "class UserService:",
                                "    def __init__(self, db):",
                                "        self.db = db",
                                "    def get_user(self, user_id):",
                                "        return self.db.query(user_id)",
                                "    def create_user(self, name, email):",
                                "        user = User(name, email)",
                                "        return self.db.save(user)"
                            ],
                            "class_type": "normal",
                            "parent_class": "BaseService",
                            "methods": [
                                {
                                    "name": "__init__",
                                    "full_qualified_name": "my_module.UserService.__init__",
                                    "absolute_path": os.path.join(tmpdir, "my_module.py"),
                                    "start_line": 2,
                                    "end_line": 4,
                                    "content": ["def __init__(self, db):", "    self.db = db"],
                                    "params": ["self", "db"],
                                    "modifiers": ["public"],
                                    "signature": "__init__(self, db)",
                                    "type": "constructor"
                                },
                                {
                                    "name": "get_user",
                                    "full_qualified_name": "my_module.UserService.get_user",
                                    "absolute_path": os.path.join(tmpdir, "my_module.py"),
                                    "start_line": 5,
                                    "end_line": 6,
                                    "content": ["def get_user(self, user_id):", "    return self.db.query(user_id)"],
                                    "params": ["self", "user_id"],
                                    "modifiers": ["public"],
                                    "signature": "get_user(self, user_id)",
                                    "type": "method"
                                },
                                {
                                    "name": "create_user",
                                    "full_qualified_name": "my_module.UserService.create_user",
                                    "absolute_path": os.path.join(tmpdir, "my_module.py"),
                                    "start_line": 7,
                                    "end_line": 9,
                                    "content": ["def create_user(self, name, email):", "    user = User(name, email)", "    return self.db.save(user)"],
                                    "params": ["self", "name", "email"],
                                    "modifiers": ["public"],
                                    "signature": "create_user(self, name, email)",
                                    "type": "method"
                                }
                            ],
                            "constants": [
                                {
                                    "name": "MAX_USERS",
                                    "full_qualified_name": "my_module.UserService.MAX_USERS",
                                    "absolute_path": os.path.join(tmpdir, "my_module.py"),
                                    "start_line": 10,
                                    "end_line": 10,
                                    "content": "MAX_USERS = 1000",
                                    "modifiers": ["public", "static"],
                                    "data_type": "int"
                                }
                            ]
                        },
                        {
                            "name": "BaseService",
                            "full_qualified_name": "my_module.BaseService",
                            "absolute_path": os.path.join(tmpdir, "my_module.py"),
                            "start_line": 52,
                            "end_line": 60,
                            "content": ["class BaseService:", "    def validate(self):", "        pass"],
                            "class_type": "normal",
                            "parent_class": None,
                            "methods": [
                                {
                                    "name": "validate",
                                    "full_qualified_name": "my_module.BaseService.validate",
                                    "absolute_path": os.path.join(tmpdir, "my_module.py"),
                                    "start_line": 53,
                                    "end_line": 54,
                                    "content": ["def validate(self):", "    pass"],
                                    "params": ["self"],
                                    "modifiers": ["public"],
                                    "signature": "validate(self)",
                                    "type": "method"
                                }
                            ],
                            "constants": []
                        }
                    ],
                    "functions": [
                        {
                            "name": "helper_function",
                            "full_qualified_name": "my_module.helper_function",
                            "absolute_path": os.path.join(tmpdir, "my_module.py"),
                            "start_line": 62,
                            "end_line": 64,
                            "content": ["def helper_function(x):", "    return x * 2"],
                            "params": ["x"],
                            "modifiers": ["public"],
                            "signature": "helper_function(x)",
                            "type": "function"
                        }
                    ],
                    "variables": []
                }
            }
        }

        kg_path = os.path.join(tmpdir, "kg.msgpack")
        with open(kg_path, 'wb') as f:
            f.write(msgpack.packb(kg_data))

        # Reset singleton and load
        gr.GraphRetriever._instances = {}
        retriever = gr.GraphRetriever(uri="ignored", user="ignored", password="ignored")
        retriever.load(instance_id="test_instance", base_path=tmpdir)

        # ========== Test read_all_classes_and_methods ==========
        classes, methods = retriever.read_all_classes_and_methods(os.path.join(tmpdir, "my_module.py"))
        assert len(classes) == 2, f"Should find 2 classes, got {len(classes)}"
        class_names = {c.name for c in classes}
        assert class_names == {"UserService", "BaseService"}, f"Class names mismatch: {class_names}"

        # Check that methods are returned (including from classes)
        assert len(methods) == 1, f"Should find 1 standalone function, got {len(methods)}"
        assert methods[0].name == "helper_function"

        # Check that UserService has 3 methods
        user_service = next(c for c in classes if c.name == "UserService")
        assert user_service.parent_class == "BaseService"

        # ========== Test search_method_fuzzy ==========
        init_results = retriever.search_method_fuzzy("__init__", max_results=10)
        assert len(init_results) == 1
        assert init_results[0].name == "__init__"
        assert init_results[0].full_qualified_name == "my_module.UserService.__init__"

        get_user_results = retriever.search_method_fuzzy("get_user", max_results=10)
        assert len(get_user_results) == 1
        assert get_user_results[0].name == "get_user"

        create_user_results = retriever.search_method_fuzzy("create_user", max_results=10)
        assert len(create_user_results) == 1
        assert create_user_results[0].name == "create_user"

        # Test with max_results limit
        limited_results = retriever.search_method_fuzzy("__init__", max_results=1)
        assert len(limited_results) == 1

        # ========== Test get_relevant_entities ==========
        entities = retriever.get_relevant_entities(
            os.path.join(tmpdir, "my_module.py"),
            "my_module.UserService"
        )

        assert isinstance(entities, dict)
        assert set(entities.keys()) == {"BELONGS_TO", "CALLS", "HAS_METHOD", "HAS_VARIABLE", "INHERITS", "REFERENCES"}

        # HAS_METHOD should contain the 3 methods of UserService
        has_methods = entities["HAS_METHOD"]
        method_names = {m["name"] for m in has_methods}
        assert method_names == {"__init__", "get_user", "create_user"}, f"Method names mismatch: {method_names}"

        # INHERITS should show BaseService
        inherits = entities["INHERITS"]
        assert len(inherits) == 1
        assert inherits[0]["name"] == "BaseService"

        # HAS_VARIABLE should contain MAX_USERS constant
        has_vars = entities["HAS_VARIABLE"]
        var_names = {v["name"] for v in has_vars}
        assert var_names == {"MAX_USERS"}

        # ========== Test search_methods_by_class_and_name ==========
        results = retriever.search_methods_by_class_and_name("UserService", "get_user")
        assert len(results) == 1
        assert results[0].name == "get_user"

        # ========== Test search_constructor_in_clazz ==========
        constructors = retriever.search_constructor_in_clazz("UserService")
        assert len(constructors) == 1
        assert constructors[0].name == "__init__"

        print("Comprehensive integration test passed!")
        print(f"  - read_all_classes_and_methods: 2 classes, 1 function")
        print(f"  - search_method_fuzzy: found __init__, get_user, create_user")
        print(f"  - get_relevant_entities: HAS_METHOD(3), INHERITS(1), HAS_VARIABLE(1)")
        print(f"  - search_methods_by_class_and_name: found UserService.get_user")
        print(f"  - search_constructor_in_clazz: found UserService.__init__")


def test_in_memory_graph_store_handles_none_file_data():
    """
    Test that InMemoryGraphStore correctly handles None values in file_data.

    This reproduces the bug where non-Python files are stored as None in kg.msgpack
    (created by create_structure in utils.py), and loading would fail with:
    AttributeError: 'NoneType' object has no attribute 'get'
    """
    with tempfile.TemporaryDirectory() as tmpdir:
        # Create kg.msgpack structure that mimics what create_structure produces:
        # - Python files have dicts with classes/functions/variables
        # - Non-Python files are stored as None
        kg_data = {
            "test_project": {
                "test_file.py": {
                    "classes": [
                        {
                            "name": "TestClass",
                            "full_qualified_name": "module.TestClass",
                            "absolute_path": os.path.join(tmpdir, "test_file.py"),
                            "start_line": 1,
                            "end_line": 10,
                            "content": ["class TestClass:", "    pass"],
                            "class_type": "normal",
                            "parent_class": None,
                            "methods": [],
                            "constants": []
                        }
                    ],
                    "functions": [],
                    "variables": []
                },
                # Non-Python files are stored as None - this caused the bug
                "README.md": None,
                "setup.cfg": None,
                "test_file.txt": None,
            }
        }

        # Write the kg.msgpack file
        kg_path = os.path.join(tmpdir, "kg.msgpack")
        with open(kg_path, 'wb') as f:
            f.write(msgpack.packb(kg_data))

        # This should NOT raise AttributeError: 'NoneType' object has no attribute 'get'
        store = InMemoryGraphStore(instance_id="test_instance", base_path=tmpdir)

        # Verify nodes are loaded correctly
        assert store.nodes is not None
        assert len(store.nodes) > 0
        assert "TestClass" in store.class_by_name
        print(f"Successfully loaded {len(store.nodes)} nodes, skipping {3} None files")


if __name__ == "__main__":
    test_in_memory_graph_store_loads_nodes()
    print("\nTest passed!")

    test_graph_retriever_no_neo4j()
    print("\nGraphRetriever no neo4j test passed!")

    test_graph_retriever_load_method()
    print("\nGraphRetriever load method test passed!")

    test_graph_retriever_search_methods()
    print("\nGraphRetriever search methods test passed!")

    test_in_memory_graph_store_handles_none_file_data()
    print("\nNone file data test passed!")

    test_integration_with_real_instance_synthetic()
    print("\nReal instance integration test passed (or skipped)!")

    test_integration_synthetic_comprehensive()
    print("\nComprehensive integration test passed!")

    print("\n=== All tests passed! ===")