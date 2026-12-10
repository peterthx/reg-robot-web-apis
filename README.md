# Robot Framework Test Automation (`robot-run-test-labs`)

Automated test suite built with **Robot Framework** for Web, API, and Regression testing, with support for local execution, parallel runs (`pabot`), Docker, and Jenkins CI/CD.

---

## Project Structure

```text
.
├── tests/                  # Robot Framework test suites (.robot)
├── resources/              # Shared keywords, page objects, and variables
├── results/                # Generated test reports (output.xml, log.html, report.html)
├── requirements.txt        # Python & Robot Framework dependencies
├── Jenkinsfile             # CI/CD regression pipeline configuration
└── README.md               # Project documentation
```

---

## Prerequisites

* **Python 3.10+** (Recommended: Python 3.12)
* **pip** (Python package manager)
* **Node.js (LTS)** *(Required only if using `robotframework-browser` / Playwright)*
* **Docker** *(Optional, for containerized test execution)*

---

## Local Setup (macOS / Linux)

1. **Clone the repository and navigate to the project folder:**
   ```bash
   cd /path/to/your/project
   ```

2. **Create and activate a virtual environment:**
   ```bash
   python3 -m venv venv
   source venv/bin/activate
   ```

3. **Install dependencies:**
   ```bash
   pip install --upgrade pip
   pip install -r requirements.txt
   ```

4. **Initialize Browser binaries *(only if using `robotframework-browser`)*:**
   ```bash
   rfbrowser init
   ```

5. **Verify the installation:**
   ```bash
   robot --version
   pip check
   ```

---

## Running Tests

Make sure your virtual environment is activated (`source venv/bin/activate`) before running commands.

### Basic Execution
```bash
# Run all tests in the tests/ directory and save reports to results/
robot -d results tests/

# Run a single test file
robot -d results tests/example.robot

# Run with a specific environment variable
robot -d results -v ENV:staging tests/
```

### Dry Run (Syntax & Keyword Validation)
Validate test syntax without executing actual actions or opening browsers:
```bash
robot --dryrun -d results tests/
```

### Filtering by Tags
```bash
# Run only tests with a specific tag
robot -d results -i regression tests/

# Exclude tests with a specific tag
robot -d results -e wip tests/
```

### Parallel Execution (Pabot)
Run multiple test suites concurrently to speed up regression runs:
```bash
pabot --processes 4 -d results tests/
```

### Rerun Failed Tests & Merge Reports
```bash
# Rerun only failed test cases from the previous run
robot --rerunfailed results/output.xml -d results --output rerun.xml tests/

# Merge the original and rerun results into a single report
rebot --merge -d results --output output.xml --log log.html --report report.html results/output.xml results/rerun.xml
```

---

## Viewing Test Reports

After execution, open the generated HTML files inside the `results/` directory in any web browser:
* **`results/report.html`** – High-level summary of pass/fail statistics.
* **`results/log.html`** – Detailed, step-by-step keyword execution logs and screenshots.

---

## Docker Execution

Pin specific image versions to keep local and CI environments consistent:
* **API / General:** `python:3.12-slim`
* **Web (Playwright / Browser Library):** `marketsquare/robotframework-browser:20.6.0`

Example command to run tests locally inside Docker:
```bash
docker run --rm --shm-size=2g \
  -v "$(pwd)":/workspace \
  -w /workspace \
  python:3.12-slim \
  bash -c "pip install -r requirements.txt && robot -d results tests/"
```

---

## CI/CD Pipeline (Jenkins)

The `Jenkinsfile` is configured for scheduled daily regression runs (02:00 `Asia/Bangkok`) and supports manual parameterized builds:

| Parameter | Default | Description |
|---|---|---|
| `ENVIRONMENT` | `staging` | Target environment (`staging`, `uat`, `dev`) |
| `INCLUDE_TAGS` | `regression` | Tags to include (leave blank to run all) |
| `EXCLUDE_TAGS` | `wip` | Tags to exclude from execution |
| `TEST_PATH` | `tests/` | Path to the test directory or `.robot` file |
| `RUN_PARALLEL` | `true` | Enable parallel execution via `pabot` |
| `PROCESSES` | `4` | Number of parallel worker processes |
| `RERUN_FAILED` | `true` | Automatically rerun failed tests once and merge reports |

---

## Troubleshooting

* **`source: no such file or directory: venv/bin/activate`**: Create the virtual environment first using `python3 -m venv venv`.
* **`pip check` reports conflicts**: Recreate the virtual environment cleanly and reinstall from `requirements.txt`.
* **Deactivate virtual environment**: Run `deactivate` when finished.
