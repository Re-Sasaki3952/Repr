"""
Enhanced logging utilities with color support and structured output.

This module provides colored logging functionality and structured error reporting
for better debugging and monitoring experience.
"""

import traceback
from enum import Enum
from typing import Optional


class LogLevel(Enum):
    """Log level enumeration"""
    DEBUG = "DEBUG"
    INFO = "INFO"
    SUCCESS = "SUCCESS"
    WARNING = "WARNING"
    ERROR = "ERROR"
    CRITICAL = "CRITICAL"


class Colors:
    """ANSI color codes for terminal output"""
    # Reset
    RESET = '\033[0m'
    
    # Basic colors
    BLACK = '\033[30m'
    RED = '\033[31m'
    GREEN = '\033[32m'
    YELLOW = '\033[33m'
    BLUE = '\033[34m'
    MAGENTA = '\033[35m'
    CYAN = '\033[36m'
    WHITE = '\033[37m'
    
    # Bright colors
    BRIGHT_BLACK = '\033[90m'
    BRIGHT_RED = '\033[91m'
    BRIGHT_GREEN = '\033[92m'
    BRIGHT_YELLOW = '\033[93m'
    BRIGHT_BLUE = '\033[94m'
    BRIGHT_MAGENTA = '\033[95m'
    BRIGHT_CYAN = '\033[96m'
    BRIGHT_WHITE = '\033[97m'
    
    # Background colors
    BG_RED = '\033[41m'
    BG_GREEN = '\033[42m'
    BG_YELLOW = '\033[43m'
    
    # Styles
    BOLD = '\033[1m'
    DIM = '\033[2m'
    UNDERLINE = '\033[4m'


class ColorLogger:
    """Enhanced logger with color support and structured error reporting"""
    
    def __init__(self, enable_colors: bool = True):
        """
        Initialize color logger.
        
        Args:
            enable_colors: Whether to enable color output
        """
        self.enable_colors = enable_colors
        
        # Color mapping for different log levels
        self.level_colors = {
            LogLevel.DEBUG: Colors.BRIGHT_BLACK,
            LogLevel.INFO: Colors.BLUE,
            LogLevel.SUCCESS: Colors.GREEN,
            LogLevel.WARNING: Colors.YELLOW,
            LogLevel.ERROR: Colors.RED,
            LogLevel.CRITICAL: Colors.BRIGHT_RED + Colors.BOLD,
        }
        
        # Repo name color (cyan for visibility)
        self.repo_color = Colors.CYAN + Colors.BOLD
    
    def _colorize(self, text: str, color: str) -> str:
        """
        Apply color to text if colors are enabled.
        
        Args:
            text: Text to colorize
            color: Color code to apply
            
        Returns:
            Colorized text or plain text if colors disabled
        """
        if not self.enable_colors:
            return text
        return f"{color}{text}{Colors.RESET}"
    
    def _format_repo_name(self, repo_name: str) -> str:
        """
        Format repository name with color.
        
        Args:
            repo_name: Repository name
            
        Returns:
            Formatted repository name
        """
        return self._colorize(f"[{repo_name}]", self.repo_color)
    
    def log(self, level: LogLevel, repo_name: str, message: str, 
            exception: Optional[Exception] = None) -> None:
        """
        Log a message with specified level and optional exception details.
        
        Args:
            level: Log level
            repo_name: Repository name for context
            message: Log message
            exception: Optional exception for detailed error reporting
        """
        # Format level indicator
        if level not in self.level_colors:
            raise KeyError(f"Unsupported log level: {level}. Supported levels: {list(self.level_colors.keys())}")
        level_color = self.level_colors[level]
        level_indicator = self._colorize(f"{level.value:>8}", level_color)
        
        # Format repo name
        repo_formatted = self._format_repo_name(repo_name)
        
        # Main log message
        print(f"{level_indicator} {repo_formatted} {message}")
        
        # Add exception details if provided
        if exception and level in [LogLevel.ERROR, LogLevel.CRITICAL]:
            self._log_exception(repo_name, exception)
    
    def _log_exception(self, repo_name: str, exception: Exception) -> None:
        """
        Log detailed exception information.
        
        Args:
            repo_name: Repository name for context
            exception: Exception to log
        """
        repo_formatted = self._format_repo_name(repo_name)
        
        # Exception type and message
        exc_type = type(exception).__name__
        exc_msg = str(exception)
        
        print(f"         {repo_formatted} {self._colorize('Exception:', Colors.RED)} {exc_type}: {exc_msg}")
        
        # Traceback information
        if hasattr(exception, '__traceback__') and exception.__traceback__:
            tb_lines = traceback.format_tb(exception.__traceback__)
            for line in tb_lines:
                # Clean up traceback line
                clean_line = line.strip().replace('\n', ' → ')
                if clean_line:
                    print(f"         {repo_formatted} {self._colorize('Traceback:', Colors.DIM)} {clean_line}")
    
    def debug(self, repo_name: str, message: str) -> None:
        """Log debug message"""
        self.log(LogLevel.DEBUG, repo_name, message)
    
    def info(self, repo_name: str, message: str) -> None:
        """Log info message"""
        self.log(LogLevel.INFO, repo_name, message)
    
    def success(self, repo_name: str, message: str) -> None:
        """Log success message"""
        self.log(LogLevel.SUCCESS, repo_name, message)
    
    def warning(self, repo_name: str, message: str) -> None:
        """Log warning message"""
        self.log(LogLevel.WARNING, repo_name, message)
    
    def error(self, repo_name: str, message: str, exception: Optional[Exception] = None) -> None:
        """Log error message with optional exception details"""
        self.log(LogLevel.ERROR, repo_name, message, exception)
    
    def critical(self, repo_name: str, message: str, exception: Optional[Exception] = None) -> None:
        """Log critical error message with optional exception details"""
        self.log(LogLevel.CRITICAL, repo_name, message, exception)
    
    def command_start(self, repo_name: str, command: str) -> None:
        """
        Log command execution start.
        
        Args:
            repo_name: Repository name
            command: Command being executed
        """
        cmd_display = command if isinstance(command, str) else ' '.join(command)
        self.info(repo_name, f"Executing: {self._colorize(cmd_display, Colors.BRIGHT_BLUE)}")
    
    def command_success(self, repo_name: str, command: str) -> None:
        """
        Log successful command execution.
        
        Args:
            repo_name: Repository name
            command: Command that was executed
        """
        cmd_display = command if isinstance(command, str) else ' '.join(command)
        self.success(repo_name, f"Successfully executed: {cmd_display}")
    
    def command_error(self, repo_name: str, command: str, exception: Exception) -> None:
        """
        Log command execution error.
        
        Args:
            repo_name: Repository name
            command: Command that failed
            exception: Exception that occurred
        """
        cmd_display = command if isinstance(command, str) else ' '.join(command[:2]) + "..."
        self.error(repo_name, f"Command failed: {cmd_display}", exception)


# Global logger instance
logger = ColorLogger()


def set_color_enabled(enabled: bool) -> None:
    """
    Enable or disable color output globally.
    
    Args:
        enabled: Whether to enable colors
    """
    global logger
    logger.enable_colors = enabled


def get_logger() -> ColorLogger:
    """
    Get the global logger instance.
    
    Returns:
        Global ColorLogger instance
    """
    return logger