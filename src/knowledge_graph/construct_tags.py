import ast
import builtins
import inspect
import os
import warnings
from collections import namedtuple
from pathlib import Path, PosixPath

import chardet
from grep_ast import filename_to_lang
from pygments.lexers import guess_lexer_for_filename
from pygments.token import Token
from pygments.util import ClassNotFound
from tqdm import tqdm
# tree_sitter_languages is incompatible with tree-sitter>=0.22 (pinned 0.25.1 in uv.lock):
# get_parser() raises "__init__() takes exactly 1 argument". Use the language pack instead.
from tree_sitter import Query, QueryCursor
from tree_sitter_language_pack import get_language, get_parser

from .storage_manager import get_storage_manager
from .utils import create_structure
from ..config import STORAGE_BACKEND
from ..logging_manager import LoggerManager

# Suppress tree-sitter future warnings
warnings.simplefilter("ignore", category=FutureWarning)

# Tag tuple for storing code tags
Tag = namedtuple("Tag", "rel_fname fname line name kind category info")

# Initialize logger
logger_manager = LoggerManager()
logger = logger_manager.logger


class CodeGraph:
    def __init__(self, instance_id, root=None, container_repo_path="/testbed"):
        """
        Initialize CodeGraph with the given root directory.
        
        Args:
            instance_id (str): SWE-Bench instance ID
            root (str, optional): Root directory path. Defaults to current working directory.
            container_repo_path (str): The repository path in container for path replacement
        """
        if not root:
            root = os.getcwd()
        self.root = str(root)
        self.container_repo_path = container_repo_path
        logger.info(f"Initializing CodeGraph with root: {self.root}")

        # Build repository structure and save using configured storage backend
        logger.info("Building repository structure...")
        self.structure = create_structure(self.root, instance_id)

        # Replace host paths with container paths in structure data
        self._replace_paths_in_structure()

        # Initialize storage manager
        self.storage_manager = get_storage_manager()
        logger.info(f"Using storage backend: {STORAGE_BACKEND}")

        # Create output directory with instance ID and save structure
        output_dir = Path(__file__).resolve().parent.parent.parent / "outputs" / instance_id
        output_dir.mkdir(parents=True, exist_ok=True)
        kg_path = output_dir / "kg"
        logger.info(f"Saving structure to {kg_path}")
        self.storage_manager.save_structure(self.structure, kg_path)

        # Ensure structure is wrapped under root folder name
        if not isinstance(self.structure, dict) or os.path.basename(self.root) not in self.structure:
            self.structure = {os.path.basename(self.root): self.structure}

        logger.info("CodeGraph initialization completed")

    def _replace_paths_in_structure(self):
        """Replace host paths with container paths in structure data."""

        def replace_paths_recursive(data):
            if isinstance(data, dict):
                for key, value in data.items():
                    if key == "absolute_path" and isinstance(value, str):
                        # Replace host path with container path
                        root_str = str(self.root)
                        if value.startswith(root_str):
                            data[key] = value.replace(root_str, self.container_repo_path, 1)
                    elif isinstance(value, (dict, list)):
                        replace_paths_recursive(value)
            elif isinstance(data, list):
                for item in data:
                    if isinstance(item, (dict, list)):
                        replace_paths_recursive(item)

        replace_paths_recursive(self.structure)
        logger.info("Replaced host paths with container paths in structure data")

    def get_rel_fname(self, fname):
        return os.path.relpath(str(fname), str(self.root))

    def get_mtime(self, fname):
        try:
            return os.path.getmtime(str(fname))
        except FileNotFoundError:
            return None

    def std_proj_funcs(self, code, fname):
        """
        Extract standard library functions and libraries from the code.
        
        Args:
            code (str): The source code to analyze
            fname (str): The file name being processed
            
        Returns:
            tuple: (std_funcs, std_libs) - lists of standard functions and libraries
        """
        fname_str = str(fname)
        # logger.debug(f"Extracting standard library functions from {fname_str}")
        std_funcs, std_libs = [], []

        try:
            tree = ast.parse(code)
        except SyntaxError as e:
            logger.warning(f"Syntax error in file {fname_str}: {e}")
            return std_funcs, std_libs

        lines = code.split('\n')

        for node in ast.walk(tree):
            if isinstance(node, (ast.Import, ast.ImportFrom)):
                stmt = lines[node.lineno - 1].strip()
                try:
                    exec(stmt)
                except Exception as e:
                    # logger.debug(f"Failed to execute import statement: {stmt}, error: {e}")
                    continue

                # Extract imported names
                names = []
                if isinstance(node, ast.Import):
                    names = [alias.name for alias in node.names]
                else:  # ast.ImportFrom
                    names = [alias.name for alias in node.names]

                for name in names:
                    std_libs.append(name)
                    # Determine if this is a builtin or needs evaluation
                    member = name if name not in builtins.__dict__ else builtins
                    try:
                        # Get callable members from the module
                        std_funcs.extend([n for n, m in inspect.getmembers(eval(member)) if callable(m)])
                    except Exception as e:
                        # logger.debug(f"Failed to get members from {member}, error: {e}")
                        continue

        # logger.debug(f"Found {len(std_funcs)} standard functions and {len(std_libs)} standard libraries")
        return std_funcs, std_libs

    def get_tags(self, fname, rel_fname):
        if self.get_mtime(str(fname)) is None:
            return []
        return list(self.get_tags_raw(str(fname), str(rel_fname)))

    def get_tags_raw(self, fname, rel_fname):
        """
        Extract tags from a file using tree-sitter and other parsing methods.
        
        Args:
            fname (str): The full file path
            rel_fname (str): The relative file path
            
        Yields:
            Tag: Tag objects containing information about definitions and references
        """
        fname_str = str(fname)
        rel_fname_str = str(rel_fname)
        # logger.debug(f"Processing file: {fname_str}")

        # Load structure info for this file
        # logger.debug(f"Loading structure info for {rel_fname_str}")
        parts = rel_fname_str.split(os.sep)
        subtree = self.structure.get(os.path.basename(str(self.root)), {})
        for part in parts:
            subtree = subtree.get(part, {}) if isinstance(subtree, dict) else {}

        # Read code with encoding detection
        # logger.debug(f"Reading file with encoding detection: {fname}")
        try:
            with open(fname, 'rb') as f:
                raw = f.read()
        except Exception as e:
            logger.error(f"Failed to read file {fname}: {e}")
            return

        try:
            code = raw.decode('utf-8')
        except UnicodeDecodeError:
            # Detect encoding and decode, replace failed bytes
            try:
                detect = chardet.detect(raw)
                enc = detect.get('encoding') or 'latin-1'
                code = raw.decode(enc, errors='replace')
                # logger.debug(f"File encoding detected as {enc}")
            except Exception as e:
                logger.error(f"Failed to detect encoding for {fname}: {e}")
                return

        lines = code.splitlines()

        # Parse with tree-sitter
        # logger.debug(f"Parsing with tree-sitter: {fname}")
        lang = filename_to_lang(fname)
        if not lang:
            logger.warning(f"Could not determine language for {fname}")
            return

        try:
            parser = get_parser(lang)
            tree = parser.parse(code.encode('utf-8'))
        except Exception as e:
            logger.error(f"Failed to parse {fname} with tree-sitter: {e}")
            return

        # AST fallback for source info
        try:
            tree_ast = ast.parse(code)
        except Exception as e:
            # logger.debug(f"AST parsing failed for {fname}: {e}")
            tree_ast = None

        # Filter standard library functions
        # logger.debug(f"Filtering standard library functions: {fname}")
        try:
            std_funcs, std_libs = self.std_proj_funcs(code, fname)
        except Exception as e:
            # logger.debug(f"Failed to extract standard functions from {fname}: {e}")
            std_funcs, std_libs = [], []

        # Capture definitions and references
        # logger.debug(f"Capturing definitions and references: {fname}")
        try:
            query = Query(get_language(lang), """
                (class_definition name: (identifier) @name.definition.class)
                (function_definition name: (identifier) @name.definition.function)
                (call function: [(identifier) @name.reference.call
                                  (attribute attribute: (identifier) @name.reference.call)])
            """)
            # tree-sitter>=0.23 returns {capture_name: [nodes]}; flatten to the old
            # [(node, capture_name)] form in source order
            captures = sorted(
                ((node, tag) for tag, nodes in QueryCursor(query).captures(tree.root_node).items()
                 for node in nodes),
                key=lambda nt: (nt[0].start_byte, nt[1]),
            )
        except Exception as e:
            logger.error(f"Failed to create query for {fname}: {e}")
            return

        saw = set()
        tag_count = 0
        for node, tag in captures:
            kind = 'def' if 'definition' in tag else 'ref'
            saw.add(kind)
            try:
                name = node.text.decode('utf-8')
            except Exception as e:
                # logger.debug(f"Failed to decode node text: {e}")
                continue

            # Skip standard library functions, libraries, and builtins
            if name in std_funcs or name in std_libs or name in dir(builtins):
                continue

            category = 'class' if 'class ' in lines[node.start_point[0]] else 'function'
            info = ''
            line_nums = [node.start_point[0], node.end_point[0]]

            tag_count += 1
            yield Tag(rel_fname, fname, line_nums, name, kind, category, info)

        # logger.debug(f"Found {tag_count} tags in {fname}")

        # Fallback: if no definitions found but refs exist, or vice versa, skip
        if 'ref' in saw or 'def' not in saw:
            # logger.debug(f"Skipping pygments fallback for {fname}")
            return

        # Pygments fallback to capture tokens
        # logger.debug(f"Using pygments fallback: {fname}")
        try:
            lexer = guess_lexer_for_filename(fname, code)
        except ClassNotFound:
            # logger.debug(f"Could not find lexer for {fname}")
            return

        tokens = [t[1] for t in lexer.get_tokens(code) if t[0] in Token.Name]
        for name in tokens:
            tag_count += 1
            yield Tag(rel_fname, fname, -1, name, 'ref', 'function', '')

        # logger.debug(f"Total tags found in {fname}: {tag_count}")

    def find_src_files(self, directory):
        """
        Recursively find all Python source files in a directory.
        
        Args:
            directory (str): The directory to search
            
        Returns:
            list: List of Python file paths
        """
        directory_str = str(directory)
        # logger.debug(f"Scanning directory for Python files: {directory_str}")
        files = []
        try:
            for entry in os.scandir(directory_str):
                if entry.is_file() and entry.name.endswith('.py'):
                    files.append(entry.path)
                    # logger.debug(f"Found Python file: {entry.path}")
                elif entry.is_dir() and entry.name != '.venv':
                    files.extend(self.find_src_files(entry.path))
        except Exception as e:
            logger.warning(f"Error scanning directory {directory_str}: {e}")
        return files

    def find_files(self, paths):
        """
        Find all Python files from a list of paths (files or directories).
        
        Args:
            paths (list): List of file or directory paths
            
        Returns:
            list: List of Python file paths
        """
        # logger.debug(f"Finding Python files from paths: {paths}")
        py_files = []
        for path in paths:
            # For linux and MacOS, path will be PosixPath or other type
            if type(path) != PosixPath:
                if os.path.isdir(path):
                    # logger.debug(f"Processing directory: {path}")
                    py_files.extend(self.find_src_files(path))
                elif path.endswith('.py'):
                    # logger.debug(f"Adding Python file: {path}")
                    py_files.append(str(path))
            else:
                if os.path.isdir(str(path)):
                    # logger.debug(f"Processing directory: {path}")
                    py_files.extend(self.find_src_files(str(path)))
                elif str(path).endswith('.py'):
                    # logger.debug(f"Adding Python file: {path}")
                    py_files.append(str(path))
        logger.info(f"Found {len(py_files)} Python files")
        return py_files


def run(instance_id: str, dir_name: str, force: bool = False, container_repo_path: str = "/testbed"):
    """
    Main function to run the code graph construction process.
    
    Args:
        instance_id (str): SWE-Bench instance
        dir_name (str): The directory to analyze
        force (bool): Force rebuild even if files exist
        container_repo_path (str): The repository path in container for path replacement
    """
    logger.info(f"Starting code graph construction for directory: {dir_name}")

    # Set up logging to file
    output_dir = Path(__file__).resolve().parent.parent.parent / "outputs" / instance_id
    output_dir.mkdir(parents=True, exist_ok=True)
    log_path = output_dir / f"{instance_id}.log"
    logger_manager.change_log_path(log_path)

    logger.info(f"Log file configured at: {log_path}")

    # Check if knowledge graph files already exist
    storage_manager = get_storage_manager()
    kg_file = storage_manager.get_structure_file_path(output_dir / "kg")
    tags_file = storage_manager.get_tags_file_path(output_dir / "tags")

    if kg_file.exists() and tags_file.exists() and not force:
        logger.info(f"Knowledge graph files already exist, skipping construction:")
        logger.info(f"  Structure file: {kg_file}")
        logger.info(f"  Tags file: {tags_file}")
        logger.info(f"Use --force to rebuild or delete existing files manually")
        return
    elif force and (kg_file.exists() or tags_file.exists()):
        logger.info(f"Force rebuild requested, removing existing files...")
        if kg_file.exists():
            kg_file.unlink()
            logger.info(f"Removed: {kg_file}")
        if tags_file.exists():
            tags_file.unlink()
            logger.info(f"Removed: {tags_file}")

    # Initialize CodeGraph
    logger.info("Initializing CodeGraph...")
    dir_name_str = str(dir_name)
    cg = CodeGraph(instance_id=instance_id, root=dir_name_str, container_repo_path=container_repo_path)
    logger.info("CodeGraph initialized successfully")

    # Find Python files to process
    logger.info("Finding Python files to process...")
    py_files = cg.find_files([dir_name_str])
    logger.info(f"Found {len(py_files)} Python files to process")

    def collect_tags(fname):
        """Helper function to collect tags from a file."""
        rel = cg.get_rel_fname(fname)
        return cg.get_tags(fname, rel)

    # Process files and collect tags
    all_tags = []
    logger.info("Processing files to collect tags...")
    for f in tqdm(py_files, desc="Processing files one by one"):
        try:
            # logger.debug(f"Collecting tags from {f}")
            tags = collect_tags(f)
            all_tags.extend(tags)
            # logger.debug(f"Collected {len(tags)} tags from {f}")
        except Exception as e:
            logger.error(f"Error processing {f}: {e}")
            continue

    logger.info(f"Total tags collected: {len(all_tags)}")

    # Convert tags to dict format for storage and replace host paths with container paths
    tags_data = []
    for tag in all_tags:
        # Replace host path with container path to maintain consistency
        fname = str(tag.fname)
        dir_name_str = str(dir_name)
        if fname.startswith(dir_name_str):
            fname = fname.replace(dir_name_str, container_repo_path, 1)

        rel_fname = str(tag.rel_fname)
        if rel_fname.startswith(dir_name_str):
            rel_fname = rel_fname.replace(dir_name_str, container_repo_path, 1)

        tags_data.append({
            'fname': fname,
            'rel_fname': rel_fname,
            'line': tag.line,
            'name': tag.name,
            'kind': tag.kind,
            'category': tag.category,
            'info': tag.info,
        })

    # Save tags using storage manager
    logger.info("Saving tags using storage backend...")
    out_path = output_dir / "tags"
    logger.info(f"Saving tags to {out_path}")

    cg.storage_manager.save_tags(tags_data, out_path)
    # Get actual file paths for logging
    kg_file = cg.storage_manager.get_structure_file_path(output_dir / "kg")
    tags_file = cg.storage_manager.get_tags_file_path(output_dir / "tags")

    logger.info(f"🚀 Successfully generated knowledge graph files in {Path(dir_name_str).resolve()}")
    logger.info(f"Structure file: {kg_file}")
    logger.info(f"Tags file: {tags_file}")
    logger.info(f"Log file saved to {log_path}")
