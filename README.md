# Smart University Data Warehouse

A starter implementation of a university data warehouse using **SQL Server**, **Python**, and **JSON**. It demonstrates a dimensional (star-schema) model, incremental ingestion, data-quality checks, duplicate detection, ETL error logging, data lineage, and an optional SCD Type 2 pattern for student dimensions.

## Architecture

```text
JSON / source extracts
        |
        v
 Python ETL (extract -> validate -> normalize -> load)
        |                         |
        |                         +--> ETL error log
        |                         +--> data lineage
        v
 SQL Server staging tables
        |
        v
 Star schema (dw dimensions + facts)
```

## Repository layout

- `config/settings.example.json` — non-secret configuration template.
- `sql/01_create_database_objects.sql` — schemas, staging, dimensions, facts, audit tables.
- `sql/02_scd_type2.sql` — SCD Type 2 example for `dw.Dim_Student`.
- `src/` — configuration, validation, SQL access, lineage, and ETL orchestration.
- `sample_data/` — small synthetic JSON input files.
- `tests/` — unit tests for validation and duplicate detection.

## Quick start

1. Install Python 3.10+ and SQL Server.
2. Create a virtual environment and install dependencies:
   ```bash
   python -m venv .venv
   # Windows: .venv\\Scripts\\activate
   # macOS/Linux: source .venv/bin/activate
   pip install -r requirements.txt
   ```
3. Copy `config/settings.example.json` to `config/settings.json` and update the server/database values. Do not commit passwords or tokens.
4. Run the SQL scripts in order in SQL Server Management Studio:
   - `sql/01_create_database_objects.sql`
   - `sql/02_scd_type2.sql`
5. Set `WAREHOUSE_CONFIG=config/settings.json` and run:
   ```bash
   python -m src.etl --input sample_data/students.json --source-name student-json
   ```

## Data contract

The sample student JSON expects records with `student_id`, `first_name`, `last_name`, `email`, `department`, and optional `updated_at`. The examples are synthetic; replace them with approved university source extracts and map their real columns before production use.

## Quality and operational behavior

- Required-field and email-format validation.
- Duplicate detection by business key (`student_id`).
- Invalid records are written to `audit.ETL_ErrorLog` when SQL Server is configured.
- Successful source batches are recorded in `audit.Data_Lineage`.
- Staging loads are keyed by source business IDs; warehouse dimension/fact loading should be extended to match the university's approved database design.
- SCD Type 2 is provided as a separate SQL pattern. Confirm business rules and the existing dimension schema before enabling it.

## Security

- No real credentials are included.
- Keep `config/settings.json`, `.env`, exports, and production data out of Git.
- Use a least-privilege SQL Server account and rotate any credential that has been exposed.
- Prefer Windows Integrated Authentication or a managed secret store where available.

## Tests

```bash
python -m unittest discover -s tests -v
```

This is a clean, extensible project baseline—not a claim that it is already connected to or approved against a university production database. Validate table mappings, retention rules, and SCD2 policy with the database-design owner before deployment.
