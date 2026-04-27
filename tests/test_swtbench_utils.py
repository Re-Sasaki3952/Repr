"""
Tests for swtbench utils - specifically get_environment_yml_by_commit

TDD Cycle: RED (failing tests) -> GREEN (implement) -> REFACTOR
"""
import pytest
import unittest.mock as mock


MATPLOTLIB_ENV_YML = """
# To set up a development environment using conda run:
#
#   conda env create -f environment.yml
#   conda activate mpl-dev
#   pip install -e .
#
name: testbed
channels:
  - conda-forge
dependencies:
  # runtime dependencies
  - cairocffi
  - contourpy>=1.0.1
  - cycler>=0.10.0
  - fonttools>=4.22.0
  - importlib-resources>=3.2.0
  - kiwisolver>=1.0.1
  - numpy>=1.21
  - pillow>=6.2
  - pybind11>=2.6.0
  - pygobject
  - pyparsing>=2.3.1
  - pyqt
  - python-dateutil>=2.1
  - setuptools
  - setuptools_scm
  - wxpython
  # building documentation
  - colorspacious
  - graphviz
  - ipython
  - ipywidgets
  - numpydoc>=0.8
  - packaging
  - pydata-sphinx-theme
  - pyyaml
  - sphinx>=1.8.1,!=2.0.0
  - sphinx-copybutton
  - sphinx-gallery>=0.12
  - sphinx-design
  - pip
  - pip:
      - mpl-sphinx-theme
      - sphinxcontrib-svg2pdfconverter
      - pikepdf
  # testing
  - coverage
  - flake8>=3.8
  - flake8-docstrings>=1.4.0
  - gtk4
  - ipykernel
  - nbconvert[execute]!=6.0.0,!=6.0.1,!=7.3.0,!=7.3.1
  - nbformat!=5.0.0,!=5.0.1
  - pandas!=0.25.0
  - psutil
  - pre-commit
  - pydocstyle>=5.1.0
  - pytest!=4.6.0,!=5.4.0
  - pytest-cov
  - pytest-rerunfailures
  - pytest-timeout
  - pytest-xdist
  - tornado
  - pytz
  - black
"""


class TestMatplotlibNodefaultsChannel:
    """Test suite for adding nodefaults channel to matplotlib environment.yml"""

    def test_matplotlib_adds_nodefaults_after_conda_forge(self):
        """matplotlib environment.yml should have nodefaults channel added after conda-forge"""
        # Import here to avoid cache issues
        from src.swtbench.utils import get_environment_yml_by_commit

        # Clear cache to ensure fresh test
        get_environment_yml_by_commit.cache_clear()

        with mock.patch('requests.get') as mock_get:
            mock_response = mock.Mock()
            mock_response.status_code = 200
            mock_response.text = MATPLOTLIB_ENV_YML
            mock_get.return_value = mock_response

            result = get_environment_yml_by_commit(
                "matplotlib/matplotlib",
                "abc123",
                "testbed"
            )

        lines = result.split('\n')
        conda_forge_idx = None
        nodefaults_idx = None

        for i, line in enumerate(lines):
            if '- conda-forge' in line:
                conda_forge_idx = i
            if '- nodefaults' in line:
                nodefaults_idx = i

        assert conda_forge_idx is not None, "conda-forge channel not found"
        assert nodefaults_idx is not None, "nodefaults channel not found after conda-forge"
        assert nodefaults_idx == conda_forge_idx + 1, \
            f"nodefaults should be immediately after conda-forge, but nodefaults is at line {nodefaults_idx} and conda-forge is at line {conda_forge_idx}"

    def test_matplotlib_environment_name_is_changed(self):
        """matplotlib environment.yml should have name changed to env_name"""
        from src.swtbench.utils import get_environment_yml_by_commit

        get_environment_yml_by_commit.cache_clear()

        with mock.patch('requests.get') as mock_get:
            mock_response = mock.Mock()
            mock_response.status_code = 200
            mock_response.text = MATPLOTLIB_ENV_YML
            mock_get.return_value = mock_response

            result = get_environment_yml_by_commit(
                "matplotlib/matplotlib",
                "abc123",
                "myenv"
            )

        # Check that the name line is changed (there may be comments before it)
        assert any(line == "name: myenv" for line in result.split('\n')), \
            f"Expected 'name: myenv' in output, got lines: {[l for l in result.split(chr(10)) if 'name:' in l]}"

    def test_non_matplotlib_does_not_add_nodefaults(self):
        """non-matplotlib repos should not have nodefaults added"""
        from src.swtbench.utils import get_environment_yml_by_commit

        get_environment_yml_by_commit.cache_clear()

        # Using xarray which is in MAP_REPO_TO_ENV_YML_PATHS but is not matplotlib
        non_mpl_yml = """
name: testbed
channels:
  - conda-forge
dependencies:
  - numpy
"""
        with mock.patch('requests.get') as mock_get:
            mock_response = mock.Mock()
            mock_response.status_code = 200
            mock_response.text = non_mpl_yml
            mock_get.return_value = mock_response

            result = get_environment_yml_by_commit(
                "pydata/xarray",
                "abc123",
                "testbed"
            )

        assert '- nodefaults' not in result, \
            "nodefaults should not be added for non-matplotlib repos"
