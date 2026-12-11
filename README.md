# Smart University Data Warehouse

A Python + SQL Server + JSON data warehouse integrating **students, courses, enrollments, attendance, payments, and exam results**. Scope is data integration, ETL, dimensional modeling, and governance; AI/ML and analytics layers are intentionally excluded.

## Architecture
JSON source feeds -> Python ingestion -> validation + duplicate detection -> SQL Server staging -> SCD Type 2 student dimension + conformed dimensions -> fact tables. Each ingestion batch records errors, lineage counts, and a source/entity watermark.

## Repository layout
- `sql/01_create_database_objects.sql`: schemas, staging tables, dimensions, facts, and audit tables; includes the SCD2 student dimension.
- `sql/02_load_staging_to_warehouse.sql`: idempotent stored procedure that loads dimensions and facts and resolves student history at event time.
- `src/etl.py`: JSON ingestion, validation, SHA-256 hashing, staging, audit, and warehouse-load orchestration.
- `management/data_quality/`: reusable validation and duplicate detection.
- `sample_data/`: linked synthetic feeds (700 students, 6 courses, 700 enrollments, 1,400 attendance events, 700 payments, 700 exam results; 4,206 records total); see `sample_data/README.md`.
- `scripts/run_sample_etl.ps1`: runs all six sample feeds in dependency order.
- `tests/`: offline Python unit tests.
- `docs/data_model.md`: fact grains, SCD2 policy, and operational contract.

## Setup
1. Install Python 3.10+, SQL Server, and Microsoft ODBC Driver 18 for SQL Server.
2. Create a virtual environment and install dependencies:
   ```powershell
   python -m venv .venv
   .venv\\Scripts\\Activate.ps1
   pip install -r requirements.txt
   ```
3. Copy `config/settings.example.json` to `config/settings.json`. Set SQL Server and database details. Prefer Windows Integrated Authentication. Never commit local credentials.
4. For a guided setup on Windows with Windows Integrated Authentication, run this from the repository root: `./scripts/setup_and_load_sample.ps1`. It creates the database if needed, applies both SQL scripts, loads all six feeds, and runs count/integrity checks. Alternatively, execute `sql/01_create_database_objects.sql` and `sql/02_load_staging_to_warehouse.sql` manually, then run the ETL command below.
5. Load all sample feeds in one command from PowerShell:
   ```powershell
   .\\scripts\\run_sample_etl.ps1
   ```
   Or load individual feeds manually:
   ```bash
   python -m src.etl --entity student --input sample_data/students.json
   python -m src.etl --entity course --input sample_data/courses.json
   python -m src.etl --entity enrollment --input sample_data/enrollments.json
   python -m src.etl --entity attendance --input sample_data/attendance.json
   python -m src.etl --entity payment --input sample_data/payments.json
   python -m src.etl --entity exam_result --input sample_data/exam_results.json
   ```
   Add `--staging-only` to skip the stored-procedure call. Each file may be a JSON list or an object containing the corresponding collection key.

## Data model and history
- `Dim_Student`: SCD Type 2; `StudentID` is the business key, and first name, last name, email, and department are tracked. `EffectiveFrom` is the source `updated_at` timestamp (or staging load time when absent); `EffectiveTo` is exclusive; `IsCurrent` marks the active version.
- `Dim_Course`: Type 1 latest-value dimension.
- `Dim_Date` and `Dim_Department`: conformed dimensions.
- Facts: one row per enrollment ID, attendance ID, payment ID, and exam-result ID.
- Student surrogate keys are resolved using the event date, preserving historical attribution.
- Staging uses source + business key + row hash for replay idempotency. Feeds are re-scanned so late-arriving older timestamps are not discarded; the watermark records the maximum observed source timestamp.

## Data quality and governance
Required fields and type/range rules are checked before staging. Duplicate business IDs within a feed are rejected. Rejected and duplicate rows are written to `audit.ETL_ErrorLog`; batch counts are written to `audit.Data_Lineage`. Unchanged staging rows are not inserted again. Referentially unresolved enrollment rows are surfaced in the error log.

## Tests
```bash
python -m unittest discover -s tests -v
```
GitHub Actions runs the offline Python test suite on pushes and pull requests.

## Deployment limitations
The sample feeds are synthetic. This code has not been executed against a SQL Server instance in the assistant environment. The setup script and post-load verification are provided for execution on your Windows machine; successful Python unit tests alone do not prove SQL Server integration. Run both SQL scripts on a disposable test database first, validate actual source mappings/status codes, review privacy/retention rules, and perform SQL integration tests before production scheduling. The SQL procedure is designed for re-runnable loads, but operational monitoring, source-specific extraction, and production deployment approvals remain environment-specific.
