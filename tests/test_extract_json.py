"""
Tests for robust JSON extraction from LLM outputs.
"""

import pytest
from src.common_utils import extract_json_from_content


class TestExtractJsonFromContent:
    """Test robust JSON extraction for various LLM output formats."""

    def test_valid_json(self):
        """Standard valid JSON should parse correctly."""
        content = '{"keywords_identified": ["bug", "error"], "search_strategy": "grep"}'
        result = extract_json_from_content(content)
        assert result == {"keywords_identified": ["bug", "error"], "search_strategy": "grep"}

    def test_json_with_code_block(self):
        """JSON wrapped in markdown code block should parse."""
        content = '''Here is the result:
```json
{"keywords_identified": ["bug"], "search_strategy": "grep"}
```
'''
        result = extract_json_from_content(content)
        assert result == {"keywords_identified": ["bug"], "search_strategy": "grep"}

    def test_json_with_leading_text(self):
        """JSON with leading explanatory text should parse."""
        content = '''Based on the analysis, the result is:
{"keywords_identified": ["null"], "search_strategy": "binary_search"}

This indicates the bug location.'''
        result = extract_json_from_content(content)
        assert result == {"keywords_identified": ["null"], "search_strategy": "binary_search"}

    def test_json_with_trailing_text(self):
        """JSON with trailing text should parse."""
        content = '''{"keywords_identified": ["error"], "search_strategy": "grep"}
The above JSON shows the localization result.'''
        result = extract_json_from_content(content)
        assert result == {"keywords_identified": ["error"], "search_strategy": "grep"}

    def test_json_with_single_quotes(self):
        """JSON using single quotes instead of double quotes should parse."""
        content = "{'keywords_identified': ['bug'], 'search_strategy': 'grep'}"
        result = extract_json_from_content(content)
        assert result == {"keywords_identified": ["bug"], "search_strategy": "grep"}

    def test_json_with_unquoted_keys(self):
        """JSON with unquoted keys should parse."""
        content = "{keywords_identified: ['bug'], search_strategy: 'grep'}"
        result = extract_json_from_content(content)
        assert result == {"keywords_identified": ["bug"], "search_strategy": "grep"}

    def test_json_with_trailing_comma(self):
        """JSON with trailing comma should parse."""
        content = '{"keywords_identified": ["bug"], "search_strategy": "grep",}'
        result = extract_json_from_content(content)
        assert result == {"keywords_identified": ["bug"], "search_strategy": "grep"}

    def test_json_with_comments(self):
        """JSON with comments should parse."""
        content = '''{
    // This is a comment
    "keywords_identified": ["bug"],
    /* Another comment */
    "search_strategy": "grep"
}'''
        result = extract_json_from_content(content)
        assert result == {"keywords_identified": ["bug"], "search_strategy": "grep"}

    def test_json_with_newlines_in_strings(self):
        """JSON with unescaped newlines in strings should parse."""
        content = '{"message": "line1\\nline2", "count": 1}'
        result = extract_json_from_content(content)
        assert result == {"message": "line1\\nline2", "count": 1}

    def test_json_missing_closing_brace(self):
        """JSON missing closing brace should return None."""
        content = '{"keywords_identified": ["bug"], "search_strategy": "grep"'
        result = extract_json_from_content(content)
        assert result is None

    def test_json_with_mismatched_brackets(self):
        """JSON with mismatched brackets should return None."""
        content = '{"keywords_identified": ["bug"], "search_strategy": "grep"}}}'
        result = extract_json_from_content(content)
        assert result is None

    def test_plain_text_non_json(self):
        """Non-JSON text should return None."""
        content = "This is just plain text without any JSON structure."
        result = extract_json_from_content(content)
        assert result is None

    def test_json_with_python_style_booleans(self):
        """JSON with Python-style booleans (True/False/None) should parse."""
        content = '{"found": true, "count": null, "valid": False}'
        result = extract_json_from_content(content)
        assert result == {"found": True, "count": None, "valid": False}

    def test_json_with_unescaped_single_quotes_in_string(self):
        """JSON with unescaped single quotes in double-quoted strings should parse."""
        content = '{"message": "it\'s a bug", "count": 1}'
        result = extract_json_from_content(content)
        assert result == {"message": "it's a bug", "count": 1}