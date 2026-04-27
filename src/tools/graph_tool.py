import os

from langchain_core.tools import tool

from ..graph_retriever import GraphRetriever
from ..logging_manager import LoggerManager

GRAPH_RETRIEVER = GraphRetriever()
logger = LoggerManager().logger


@tool("FindMethodByName")
def find_methods_by_name(method_name: str, class_name: str = None, limit: int = 10) -> dict:
    """
    Find all methods that match a given name, optionally within a specific class.
    
    Supports two search modes:
    1. Precise search: When class_name is provided, search for methods within that specific class
    2. Fuzzy search: When class_name is None, search for methods across the entire codebase

    By default, it will only return 10 results for Fuzzy search.
    
    Args:
        method_name (str): The name or partial name of the method to search for
        class_name (str, optional): The name of the class to search within. If None, searches globally.
        limit (int, optional): The maximum number of methods to search for in Fuzzy search mode. Defaults to 10.
        
    Returns:
        dict: A dictionary with status and data:
            - status: "success" or "failure"
            - data: List of matching methods with their details if found
            - error_message: Error description if search fails
    """
    try:
        # Cap limit to 30 to prevent excessive output
        limit = min(limit, 30)
        # Precise search mode: search within specific class
        if class_name:
            search_result = GRAPH_RETRIEVER.search_methods_by_class_and_name(class_name, method_name)
            search_context = f"methods matching '{method_name}' in class '{class_name}'"
        else:
            # Fuzzy search mode: search globally without max_results limit
            search_result = GRAPH_RETRIEVER.search_method_fuzzy(method_name, max_results=limit)
            search_context = f"methods matching name '{method_name}'"

        if not search_result:
            return {
                "status": "failure",
                "data": [],
                "error_message": f"No {search_context} found. Try a different search term."
            }

        method_results = []
        for method in search_result:
            method_results.append({
                "absolute_path": method.absolute_path,
                "full_qualified_name": method.full_qualified_name,
                "content": method.content,
                "start_line": method.start_line,
                "end_line": method.end_line
            })
        return {
            "status": "success",
            "data": method_results,
            "error_message": None
        }
    except Exception as e:
        return {
            "status": "failure",
            "data": [],
            "error_message": f"Error searching for methods: {str(e)}"
        }


@tool("SearchFilesSmart")
def search_files_smart(keywords: list | str,
                       max_results: int = 10,
                       exclude_dirs: list = None,
                       root_directory: str = None,
                       min_graph_results: int = 5) -> dict:
    """
    Smart file search using both knowledge graph and filesystem.
    
    This function first attempts to search using the knowledge graph for speed,
    then falls back to filesystem search if insufficient results are found.
    Supports multiple keywords with OR relationship.
    
    Args:
        keywords (list): List of keywords to search for (OR relationship)
        max_results (int, optional): Maximum number of results to return. Defaults to 10.
        exclude_dirs (list, optional): Directories to exclude from filesystem search. 
                                     Defaults to ['reproduction', 'VUL4J'].
        root_directory (str, optional): Root directory for filesystem search. 
                                      If None, only uses knowledge graph.
        min_graph_results (int, optional): Minimum results from graph before trying filesystem. 
                                         Defaults to 5.
        
    Returns:
        dict: A dictionary with status and data:
            - status: "success" or "failure"
            - data: List of unique file paths containing any of the keywords
            - error_message: Error description if search fails
            - search_strategy: Which search methods were used
    """
    try:
        if not keywords:
            return {
                "status": "failure",
                "data": [],
                "error_message": "No keywords provided",
                "search_strategy": "none"
            }

        # Convert single keyword to list for backward compatibility
        if isinstance(keywords, str):
            keywords = [keywords]

        if exclude_dirs is None:
            exclude_dirs = ['reproduction', 'VUL4J']

        # Cap max_results to 30 to prevent excessive output
        max_results = min(max_results, 30)

        all_matched_files = set()
        used_strategies = []

        # Phase 1: Knowledge graph search
        try:
            for keyword in keywords:
                graph_result = GRAPH_RETRIEVER.search_file_by_keyword(keyword, max_results)
                all_matched_files.update(graph_result)
            used_strategies.append("knowledge_graph")
            logger.info(f"Knowledge graph search found {len(all_matched_files)} files for keywords: {keywords}")
        except Exception as e:
            logger.warning(f"Knowledge graph search failed: {e}")

        # Phase 2: Filesystem search (if needed and root_directory provided)
        if len(all_matched_files) < min_graph_results and root_directory:
            try:
                filesystem_files = set()

                # ---- 本地执行 ----
                for dirpath, dirnames, filenames in os.walk(root_directory):
                    dirnames[:] = [d for d in dirnames if d not in exclude_dirs]
                    for fname in filenames:
                        if not fname.endswith('.py'):
                            continue

                        full_path = os.path.join(dirpath, fname)

                        found_match = False
                        for keyword in keywords:
                            if keyword.lower() in fname.lower():
                                found_match = True
                                break

                            try:
                                with open(full_path, 'r', encoding='utf-8') as f:
                                    content = f.read()
                                if keyword.lower() in content.lower():
                                    found_match = True
                                    break
                            except Exception as e:
                                logger.debug(f"Error reading {full_path}: {e}")

                        if found_match:
                            filesystem_files.add(full_path)

                all_matched_files.update(filesystem_files)
                used_strategies.append("filesystem")
                logger.info(f"Filesystem search added {len(filesystem_files)} additional files")
            except Exception as e:
                logger.warning(f"Filesystem search failed: {e}")

        # Convert to list and prioritize results
        result_files = list(all_matched_files)

        # Prioritize filename matches over content matches
        if len(result_files) > max_results:
            priority_files = []
            other_files = []

            for file_path in result_files:
                fname = os.path.basename(file_path).lower()
                has_filename_match = any(keyword.lower() in fname for keyword in keywords)

                if has_filename_match:
                    priority_files.append(file_path)
                else:
                    other_files.append(file_path)

            # Take priority files first, then others to fill up to max_results
            final_result = priority_files[:max_results]
            needed = max_results - len(final_result)
            if needed > 0:
                final_result.extend(other_files[:needed])
            result_files = final_result

        return {
            "status": "success",
            "data": result_files,
            "error_message": None,
            "search_strategy": " + ".join(used_strategies) if used_strategies else "none"
        }

    except Exception as e:
        return {
            "status": "failure",
            "data": [],
            "error_message": f"Error in smart file search: {str(e)}",
            "search_strategy": "error"
        }


@tool("FindRelatedEntities")
def find_related_entities(file_path: str, full_qualified_name: str, max_results: int = 10) -> dict:
    """
    Find entities related to a specific entity through various relationships.

    Use this tool to understand how a class or method is connected to other parts of the codebase.
    Relationships include: BELONGS_TO, CALLS, HAS_METHOD, HAS_VARIABLE, INHERITS, REFERENCES

    Args:
        file_path (str): The file path containing the entity
        full_qualified_name (str): The fully qualified name of the target entity (e.g., Class.method)
        max_results (int, optional): Maximum number of results to return. Defaults to 10.

    Returns:
        dict: A dictionary with status and data:
            - status: "success" or "failure"
            - data: Dictionary of relationships if found
            - error_message: Error description if search fails
    """
    # Cap max_results to 30 to prevent excessive output
    max_results = min(max_results, 30)

    try:
        search_result = GRAPH_RETRIEVER.get_relevant_entities(file_path, full_qualified_name)
        if search_result:
            # Truncate results to max_results
            truncated_result = dict(list(search_result.items())[:max_results])
            was_truncated = len(search_result) > max_results
            return {
                "status": "success",
                "data": truncated_result,
                "error_message": None,
                "output_truncated": was_truncated
            }
        else:
            return {
                "status": "failure",
                "data": {},
                "error_message": f"No related entities found for '{full_qualified_name}' in '{file_path}'"
            }
    except Exception as e:
        return {
            "status": "failure",
            "data": {},
            "error_message": f"Error finding related entities: {str(e)}"
        }


@tool("AnalyzeFileStructure")
def analyze_file_structure(file_path: str) -> dict:
    """
    Analyze the structure of a Python file, listing all classes and methods.
    
    Use this tool to get an overview of what classes and methods are defined in a file.
    
    Args:
        file_path (str): The path to the Python file to analyze
        
    Returns:
        dict: A dictionary with status and data:
            - status: "success" or "failure"
            - data: Dictionary containing classes and methods information
            - error_message: Error description if analysis fails
    """
    try:
        # if not os.path.exists(file_path):
        #     return f"No such file or directory of {file_path}"
        classes, methods = GRAPH_RETRIEVER.read_all_classes_and_methods(file_path)

        classes_info = [
            {
                "name": cls.name,
                "full_qualified_name": cls.full_qualified_name,
                "absolute_path": cls.absolute_path,
                "start_line": cls.start_line,
                "end_line": cls.end_line
            }
            for cls in classes
        ]

        methods_info = [
            {
                "name": method.name,
                "full_qualified_name": method.full_qualified_name,
                "absolute_path": method.absolute_path,
                "start_line": method.start_line,
                "end_line": method.end_line,
                "params": method.params
            }
            for method in methods
        ]

        return {
            "status": "success",
            "data": {
                "classes": classes_info,
                "methods": methods_info
            },
            "error_message": None
        }
    except Exception as e:
        return {
            "status": "failure",
            "data": {
                "classes": [],
                "methods": []
            },
            "error_message": f"Error analyzing file structure: {str(e)}"
        }


@tool("GetClassConstructor")
def get_class_constructor(class_name: str) -> dict:
    """
    Get the constructor method (__init__) of a Python class.
    
    Use this tool when you need to understand how to instantiate a class.
    
    Args:
        class_name (str): The name of the class to get the constructor for
        
    Returns:
        dict: A dictionary with status and data:
            - status: "success" or "failure"
            - data: Constructor method information if found
            - error_message: Error description if not found
    """
    try:
        search_result = GRAPH_RETRIEVER.search_constructor_in_clazz(class_name)
        if not search_result:
            return {
                "status": "failure",
                "data": None,
                "error_message": f"No constructor found for class '{class_name}'"
            }

        constructors = []
        for method in search_result:
            constructors.append({
                "content": method.content,
                "start_line": method.start_line,
                "end_line": method.end_line
            })

        return {
            "status": "success",
            "data": constructors,
            "error_message": None
        }
    except Exception as e:
        return {
            "status": "failure",
            "data": None,
            "error_message": f"Error getting class constructor: {str(e)}"
        }


@tool("FindVariableByName")
def find_variable_by_name(file_path: str, variable_name: str) -> dict:
    """
    Find a variable by name in a specific file using the knowledge graph.
    
    Use this tool when you need to locate and understand a specific variable in a file.
    
    Args:
        file_path (str): The path to the file to search in
        variable_name (str): The name of the variable to search for
        
    Returns:
        dict: A dictionary with status and data:
            - status: "success" or "failure"
            - data: List of variable information if found
            - error_message: Error description if not found
    """
    try:
        search_result = GRAPH_RETRIEVER.search_variable_query(file_path, variable_name)

        if not search_result:
            return {
                "status": "failure",
                "data": [],
                "error_message": f"No variable '{variable_name}' found in file '{file_path}'"
            }

        variables = []
        for variable in search_result:
            variables.append({
                "absolute_path": variable.absolute_path,
                "content": variable.content,
                "start_line": variable.start_line,
                "end_line": variable.end_line
            })

        return {
            "status": "success",
            "data": variables,
            "error_message": None
        }
    except Exception as e:
        return {
            "status": "failure",
            "data": [],
            "error_message": f"Error finding variable: {str(e)}"
        }


@tool("GetClassFieldVariables")
def get_class_field_variables(class_name: str) -> dict:
    """
    Get all field variables of a class from the knowledge graph.
    
    Use this tool to understand the attributes and fields of a class.
    
    Args:
        class_name (str): The name of the class to get field variables for
        
    Returns:
        dict: A dictionary with status and data:
            - status: "success" or "failure"
            - data: List of field variables with their details
            - error_message: Error description if no fields found
    """
    try:
        if '.' in class_name:
            class_name = class_name.split('.')[-1]
        search_result = GRAPH_RETRIEVER.search_field_variables_of_class(class_name)

        if len(search_result) == 0:
            return {
                "status": "failure",
                "data": [],
                "error_message": f"No field variables found for class '{class_name}'"
            }

        variables = []
        for variable in search_result:
            variables.append({
                "name": variable.name,
                "full_qualified_name": variable.full_qualified_name,
                "data_type": variable.data_type,
                "content": variable.content
            })

        return {
            "status": "success",
            "data": variables,
            "error_message": None
        }
    except Exception as e:
        return {
            "status": "failure",
            "data": [],
            "error_message": f"Error getting class field variables: {str(e)}"
        }
