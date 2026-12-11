# Smart University Data Warehouse

A Python + SQL Server + JSON data warehouse foundation for integrating **students, courses, enrollments, attendance, payments, and exam results**. The project scope is ETL and data governance; AI and analytics are not included.

## Architecture
JSON source feeds -> Python ETL -> validation + duplicate detection -> SQL Server staging -> dimensional warehouse model. Each batch writes an error log, lineage record, and source/entity watermark.

## Repository structure
- `sql/01_create_database_objects.sql`: staging, Star Schema dimensions/facts, error log, lineage, and watermark tables.
- `src/etl.py`: entity-aware JSON ingestion with validation, hashing, incremental watermark filtering, and transactional audit writes.
- `management/data_quality/`: reusable validation and duplicate-detection rules.
- `sample_data/`: synthetic JSON examples for each feed.
- `tests/`: offline unit tests.
- `docs/data_model.md`: table grains, governance, incremental contract, and SCD2 approval gate.
- `config/settings.example.json`: non-secret SQL Server settings template.

## Setup
1. Install Python 3.10+, SQL Server, and the Microsoft ODBC Driver 18 for SQL Server.
2. Create and activate a virtual environment:
   ```bash
   python -m venv .venv
   # Windows PowerShell: .venv\\Scripts\\Activate.ps1
   # macOS/Linux: source .venv/bin/activate
   pip install -r requirements.txt
   ```
3. Copy `config/settings.example.json` to `config/settings.json`; set server/database. Prefer Windows Integrated Authentication. Never commit local settings or secrets.
4. Run `sql/01_create_database_objects.sql` in the target SQL Server database.
5. Run one feed at a time:
   ```bash
   python -m src.etl --entity student --input sample_data/students.json
   python -m src.etl --entity course --input sample_data/courses.json
   python -m src.etl --entity enrollment --input sample_data/enrollments.json
   python -m src.etl --entity attendance --input sample_data/attendance.json
   python -m src.etl --entity payment --input sample_data/payments.json
   python -m src.etl --entity exam_result --input sample_data/exam_results.json
   ```
   Each JSON file may be a list of objects or an object with the matching collection key (for example `{"students":[...]}`).

## Source field contract
All feeds require stable business IDs. Provide optional `updated_at` as an ISO-8601 timestamp to support incremental extraction. The loader stores a watermark per source and entity after a successful transaction. Records without `updated_at` are accepted as snapshot rows; stable hashes make unchanged replays idempotent.

## Data quality
- Required-field checks for every entity.
- Student email format; valid ISO dates; numeric credits/payment/score checks; non-negative payments; exam score range.
- Duplicate business IDs are rejected within each input batch and recorded.
- Unchanged records are not reinserted into staging because of the source/business-key/hash unique key.
- Rejected rows and batch counts are persisted in `audit.ETL_ErrorLog` and `audit.Data_Lineage`.

## SCD Type 2 approval gate
Student history preservation is a project requirement, but the Database Design owner must first approve the student business key, tracked attributes, effective-date rules, late-arriving updates, and historical fact lookup. Therefore no SCD2 load script is enabled in this branch yet.

## Tests
```bash
python -m unittest discover -s tests -v
```

## Important deployment note
This is an implementation baseline using synthetic sample records. It has not been connected to the university's real source systems or run against your SQL Server instance. Confirm source column mappings, status values, foreign-key business rules, retention/privacy requirements, and database design before production use.
