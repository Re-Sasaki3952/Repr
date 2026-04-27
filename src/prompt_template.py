from langchain_core.prompts import ChatPromptTemplate

BUG_LOCALIZATION_PROMPT_TEMPLATE = ChatPromptTemplate([
    ("system",
     "You are a helpful assistant that can interact with a computer to localize bug in repository."),
    ("user", """I've uploaded a python code repository in the directory {dir_name}. Consider the following issue description:

<issue_description>
{issue_description}
</issue_description>

Can you help me identify suspicious code locations that might be related to this issue? Your task is to systematically analyze the issue and precisely locate suspicious files, classes, methods, and line ranges. Follow these steps to analyze the issue:
1. Extract relevant keywords, error messages, and component names from <issue_description>
2. Use available tools to search for related code locations
3. Map search results to hierarchical structures (file → class → method → lines)
4. Rate each location based on concrete search evidence

Please provide your response in the following format:

```json
{{
  "keywords_identified": ["keyword1", "keyword2"],
  "suspicious_locations": [
    {{
      "rank": 1,
      "confidence": "HIGH|MEDIUM|LOW",
      "confidence_score": float between 0.0 and 1.0,
      "file_path": "/path/to/suspicious/file.py",
      "file_reason": "Why suspicious based on search evidence",
      "classes": [
        {{
          "class_name": "SuspiciousClass",
          "class_reason": "Why suspicious based on search evidence",
          "methods": [
            {{
              "method_name": "suspicious_method",
              "method_signature": "def suspicious_method(self, param):",
              "method_reason": "Why suspicious based on search evidence",
              "line_ranges": [{{"start_line": 45, "end_line": 52, "line_reason": "Why these lines are suspicious"}}]
            }}
          ]
        }}
      ]
    }}
  ]
}}
```

Your thinking should be thorough and so it's fine if it's very long.""")
])

ROOT_CAUSE_ANALYZER_PROMPT_TEMPLATE = ChatPromptTemplate([
    ("system",
     "You are a helpful assistant that can interact with a computer to find root cause of bug in repository."),
    ("user", """I've uploaded a python code repository in the directory {dir_name}. Consider the following issue description and suspicious locations that have been identified:

<issue_description>
{issue_description}
</issue_description>

<suspicious_locations>
{suspicious_locations}
</suspicious_locations>

Can you help me analyze the root cause of this issue? Your task is to understand the underlying logical cause of the problem based on the suspicious locations provided. Follow these steps to analyze the root cause:
1. Identify the specific error or unexpected behavior from <issue_description>
2. Trace the execution path that leads to the issue using tools to examine code
3. Detect the logical flaw causing the problem
4. Formulate the most likely root cause hypothesis

Please provide your response in the following format:

```json
{{
  "root_cause_summary": "Clear, concise explanation of the underlying cause (2-3 sentences)",
  "error_category": "type_error|logic_error|api_misuse|boundary_condition|resource_management|configuration_issue",
  "execution_path": [
    {{
      "step": 1,
      "location": "file_path:line_number",
      "description": "What happens at this step in the execution flow",
      "code_snippet": "Relevant code snippet if available"
    }}
  ],
  "focal_methods": [
    {{
      "file_path": "path/to/file.py",
      "class_name": "ClassName (if applicable)",
      "method_name": "method_name",
      "method_signature": "complete method signature",
      "role_in_bug": "How this method contributes to the bug",
      "code_snippet": "Method implementation or relevant snippet",
      "parameters": ["key parameters involved in the bug"],
      "return_type": "return type if relevant"
    }}
  ],
  "trigger_conditions": ["Specific conditions that trigger this bug"],
  "confidence_score": float between 0.0 and 1.0
}}
```

Your thinking should be thorough and so it's fine if it's very long.""")
])

TEST_GENERATION_HINTS_PROMPT_TEMPLATE = ChatPromptTemplate([
    ("system",
     "You are a helpful assistant that can interact with a computer to generate test hints following existing test framework in repository."),
    ("user", """I've uploaded a python code repository in the directory {dir_name}. Consider the following information about an issue:

<issue_description>
{issue_description}
</issue_description>

<suspicious_locations>
{suspicious_locations}
</suspicious_locations>

<root_cause_analysis>
{root_cause}
</root_cause_analysis>

Can you translate the root cause analysis into actionable guidance for creating a reproduction test? Your task is to describe what the correct behavior should be AFTER the fix, not what the buggy behavior currently is. Follow these steps:
1. Identify what buggy code currently does vs what it should do after fix
2. Describe minimal conditions to trigger the bug
3. Specify what assertion will FAIL on buggy code but PASS on fixed code
4. Follow the repository's existing test framework guidelines.
5. The test should only contain ONE test function that reproduces the bug

Please provide your guidance as a single instruction paragraph within code blocks:

```
<Your generated test hint here>
```

Your thinking should be thorough and so it's fine if it's very long.""")
])

TEST_GENERATOR_PROMPT_TEMPLATE = ChatPromptTemplate([
    ("system",
     "You are a helpful assistant that can interact with a computer to generate bug reproduction test in repository."),
    ("user", """I've uploaded a python code repository in the directory {dir_name}. The project name is {repo} (version: {version}). Consider the following information about an issue:

<issue_description>
{issue_description}
</issue_description>

<suspicious_locations>
{suspicious_locations}
</suspicious_locations>

<root_cause_analysis>
{root_cause}
</root_cause_analysis>

<test_generation_hints>
{hints}
</test_generation_hints>

Can you help me generate a self-contained test which will be executed by test command `{test_command}` in {test_file_path} that reproduces the issue? The generated test will be executed in a FRESH, ISOLATED Docker container.
The test must FAIL before the bug is fixed and PASS after the fix. This means the assertion must verify what the code SHOULD produce (correct behavior), not what it currently produces (buggy behavior). Follow these steps:
1. Target <suspicious_locations> identified above
2. Extract from <root_cause_analysis>: what buggy code does vs what it should do after fix
3. Follow <test_generation_hints> for reproduction setup and trigger conditions
4. Write ONE test function that reproduces the bug
5. Use existing test framework of the repository and explore the context you need to generate test
6. Do not execute tests during analysis — isolated environment only

Please provide the complete test file content within code blocks:

```python
<Your generated test file content here>
```

Your thinking should be thorough and so it's fine if it's very long.""")
])

EXECUTION_REVIEW_PROMPT_TEMPLATE = ChatPromptTemplate([
    ("system",
     "You are a helpful assistant that can review the alignment between issue description, test case, and test execution output."),
    ("user", """Consider the following test execution scenario:

<issue_description>
{issue_description}
</issue_description>

<suspicious_locations>
{suspicious_locations}
</suspicious_locations>

<root_cause_analysis>
{root_cause}
</root_cause_analysis>

<test_case>
{test_case}
</test_case>

<execution_results>
STDOUT:
{stdout}

STDERR:
{stderr}
</execution_results>

## Your Task

Analyze whether the test is VALID. A valid test must satisfy BOTH conditions:
1. It fails in the CURRENT (pre-fix) environment due to the bug
2. It will PASS in the FIXED environment

## Analysis Framework

You must evaluate THREE dimensions:

### 1. Bug Reproduction Check
- Does the execution failure match the failure patterns described in <issue_description>?
- Is the failure occurring for the SAME ROOT CAUSE described in the <root_cause>?
- Does the test target the correct code location described in <suspicious_locations>?

### 2. Test Logic Soundness Check
- Does the test's assertion verify CORRECT (post-fix) behavior, not buggy behavior?
  - If issue says "returns X but should return Y" → test must assert Y
  - If issue says "should raise error" → test must catch that error
  - If issue says "should NOT raise error" → test must verify normal return
- Are there INVALID patterns? `assert False`, hardcoded failures, synthetic errors that won't pass after fix

### 3. POST-FIX VIABILITY CHECK
- Will this test PASS after the bug is fixed?
- Consider the NATURE of the test's failure:
  - If the failure is "X function/feature doesn't work" → test is likely viable if it properly asserts correct behavior
  - If the failure is about FUNDAMENTAL CONSTRAINTS (language-level restrictions, serialization limits, environment issues), the test may be UNVIABLE even if the reported bug is fixed
- Ask yourself: "Could this test EVER pass?" If the test relies on patterns that fundamentally cannot work (e.g., language limitations, unserializable constructs), it is STRUCTURALLY UNVIABLE

Examples of structurally unviable tests:
- A test that uses a lambda expected to be serialized — lambdas cannot be serialized regardless of any framework fix
- A test that fails due to language-level constraints, not the specific bug being fixed
- A test whose failure would persist even after the reported bug is fixed

## Decision Criteria

- `issue_reproduced_successfully: true` ONLY if: (1) bug is reproduced AND (2) test is structurally viable (will pass post-fix)
- `issue_reproduced_successfully: false` if: test fails but is structurally unviable or targets wrong behavior
- `recommended_action: report_success` ONLY if test is valid AND bug is reproduced
- `recommended_action: regenerate_test` if: test has ANY issue (wrong assertion, structurally unviable, targets wrong bug)

## Output Format

```json
{{
    "issue_reproduced_successfully": boolean,
    "confidence_score": float between 0.0 and 1.0,
    "reasoning": "Detailed explanation covering: (1) bug reproduction analysis, (2) test logic soundness, (3) post-fix viability — specifically address whether this test could pass after the fix or if it relies on fundamentally unviable patterns. IMPORTANT: State explicitly whether this test WILL or WILL NOT pass after the bug is fixed.",
    "suggestion": "If the test is invalid, structurally unviable, or won't pass post-fix, describe specifically what needs to change.",
    "recommended_action": "report_success" or "regenerate_test"
}}
```""")
])

CONTEXT_COMPRESSOR_PROMPT_TEMPLATE = ChatPromptTemplate([
    ("system", "Your thinking should be thorough and so it's fine if it's very long."),
    ("user", """I need you to compress the following conversation history while preserving all essential information for continuing the debugging process. Preserve completely: original problem statement, identified root cause, and final conclusions. Summarize efficiently: tool call results keeping only unique and important findings. Maintain flow: logical progression from problem → analysis → findings → current status. Remove redundancy: duplicate information, verbose explanations, and repeated failed attempts. Target compressing to ~40% of original length while retaining 95%+ of critical information.

<conversation_history>
{conversation_history}
</conversation_history>

Please provide the compressed output in the following format:

## Problem Summary
[Complete original problem statement - DO NOT SUMMARIZE]

## Root Cause Analysis
[Identified root cause and key reasoning - PRESERVE COMPLETELY]

## Investigation Summary
[Condensed summary of tool calls and findings, removing duplicates]

## Current Status
[Where we are in the debugging process and next steps]

## Key Findings
[Important discoveries, code insights, and diagnostic information]""")
])
