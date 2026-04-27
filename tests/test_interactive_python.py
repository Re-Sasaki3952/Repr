import sys
import os

# Add the src directory to the path so we can import the tools
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src.tools.interactive_python import interactive_python


def test_interactive_python_basic():
    """Test basic Python code execution"""
    result = interactive_python.invoke({
        "code": "print('Hello, World!')",
        "description": "Prints Hello World"
    })
    
    print("Basic test result:")
    print(result)
    
    assert result["status"] == "success"
    assert "Hello, World!" in result["data"]["stdout"]
    print("Basic test passed!")


def test_interactive_python_error():
    """Test Python code with errors"""
    result = interactive_python.invoke({
        "code": "print(undefined_variable)",
        "description": "Try to print undefined variable"
    })
    
    print("\nError test result:")
    print(result)
    
    assert result["status"] == "failure"
    assert result["error_message"] is not None
    print("Error test passed!")


def test_interactive_python_dangerous_code():
    """Test that dangerous code patterns are rejected"""
    result = interactive_python.invoke({
        "code": "import os; os.system('ls')",
        "description": "Try to execute system command"
    })
    
    print("\nDangerous code test result:")
    print(result)
    
    assert result["status"] == "failure"
    assert "dangerous pattern" in result["error_message"]
    print("Dangerous code rejection test passed!")


if __name__ == "__main__":
    test_interactive_python_basic()
    test_interactive_python_error()
    test_interactive_python_dangerous_code()
    print("\nAll tests passed!")