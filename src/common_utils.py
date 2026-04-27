import json
import os
import re

from typing import Dict, Union, Any


def extract_code(input: str) -> str | None:
    # 使用正则表达式查找Java代码块
    pattern = r"```(python)?(.*?)```"
    matches = re.findall(pattern, input, re.DOTALL)
    for match in matches:
        return match[1].strip()

    return None


def extract_json_from_content(content: str) -> Dict[str, Any] | None:
    """
    Extract JSON from LLM output content.

    Args:
        content: LLM output content

    Returns:
        Parsed JSON dictionary, or None if parsing fails
    """
    try:
        # First try to parse the entire content directly
        return json.loads(content.strip())
    except json.JSONDecodeError:
        # Try to extract from JSON code blocks
        json_match = re.search(r"```json\s*\n(.*?)\n```", content, re.DOTALL | re.IGNORECASE)
        if json_match:
            try:
                return json.loads(json_match.group(1).strip())
            except json.JSONDecodeError:
                pass

        return None


def get_test_result_from_report(test_report: Union[Dict, str]) -> str:
    """
    Determine test result directly from pytest exit code in test_report.
    
    Args:
        test_report: a dict with return_code

    Returns:
        "Issue Resolved", "Issue Reproduced", "Other Issues", "Execute Error", or "Unknown"
    """
    if isinstance(test_report, dict) and "return_code" in test_report:
        exit_code = test_report["return_code"]

        if exit_code == 0:
            return "Issue Resolved"
        elif exit_code == 1:
            return "Issue Reproduced"
        elif exit_code >= 2:
            return "Other Issues"
        else:  # Negative codes (timeouts, etc.)
            return "Execute Error"
    else:
        return "Unknown"


def add_record(log_dir, name, test_case_results, root_cause, hints):
    """
    Save test case results using new structure with raw execution data.
    
    Args:
        log_dir: Log directory path
        name: Instance name/ID
        test_case_results: List of test case results with new structure
        root_cause: Root cause analysis result
        hints: Test generation hints
    """
    with open(os.path.join(log_dir, "record.jsonl"), "a") as f:
        for i, test_case in enumerate(test_case_results):
            record = {
                "name": name,
                "test_case_index": i,
                "issue_reproduced_successfully": test_case.get("issue_reproduced_successfully", False),
                "raw_test_output": test_case.get("raw_test_output", {}),
                "execution_review_result": test_case.get("execution_review_result", {}),
                "root_cause": root_cause,
                "hints": hints
            }
            f.write(json.dumps(record) + "\n")


def add_test_case(log_dir, name, test_case_results, root_cause, hints):
    """
    Save detailed test case information using new structure.
    
    Args:
        log_dir: Log directory path  
        name: Instance name/ID
        test_case_results: List of test case results with new structure
        root_cause: Root cause analysis result
        hints: Test generation hints
    """
    with open(os.path.join(log_dir, "test_case.jsonl"), "a") as f:
        for i, test_case in enumerate(test_case_results):
            record = {
                "name": name,
                "test_case_index": i,
                "test_case": test_case.get("test_case", ""),
                "issue_reproduced_successfully": test_case.get("issue_reproduced_successfully", False),
                "raw_test_output": test_case.get("raw_test_output", {}),
                "execution_review_result": test_case.get("execution_review_result", {}),
                "root_cause": root_cause,
                "hints": hints,
                "feedback_times": test_case.get("feedback_times", 0)
            }
            f.write(json.dumps(record) + "\n")


def code_to_patch(file_path: str, content: str, is_new: bool = True) -> str:
    """
    Convert complete file content to git diff format.

    Args:
        file_path: File path in the repository (e.g., "tests/test_example.py")
        content: Complete file content
        is_new: Whether this is a new file, ignored for now

    Returns:
        Git diff format string like:
        diff --git a/tests/test_example.py b/tests/test_example.py
        new file mode 100644
        index 0000000..e69de29
        --- /dev/null
        +++ b/tests/test_example.py
        @@ -0,0 +1,10 @@
        +from django.test import SimpleTestCase
        +...
    """
    content_lines = content.rstrip("\n").split("\n") if content else []
    lines = [f"diff --git a/{file_path} b/{file_path}"]

    lines.append("new file mode 100644")
    lines.append("index 0000000..e69de29")
    lines.append("--- /dev/null")
    lines.append(f"+++ b/{file_path}")
    lines.append(f"@@ -0,0 +1,{len(content_lines)} @@")

    for line in content_lines:
        lines.append(f"+{line}")

    return "\n".join(lines) + "\n"
