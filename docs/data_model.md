# Smart University Data Warehouse - Data Model

## Scope and architecture
Integrate students, courses, enrollments, attendance, payments, and exam results using JSON feeds, Python ETL, SQL Server staging, and a Star Schema. AI/ML and analytics are outside scope.

## Staging contract
Each staging row stores source system, source update timestamp, batch ID, SHA-256 hash, and load timestamp. A unique key over business ID, source, and hash prevents unchanged replay insertion. The ETL re-scans input feeds and relies on this idempotency key rather than dropping older timestamps behind a high watermark; this allows late-arriving source versions to be considered.

## Dimensions
- `Dim_Student`: SCD Type 2. Business key: `StudentID`. Tracked attributes: first name, last name, email, department. `EffectiveFrom` is inclusive; `EffectiveTo` is exclusive; null end means open-ended; exactly one row per business key is current. Source `updated_at` is preferred, otherwise staging load time is used. Late-arriving versions are inserted into their source-time interval where a later version exists.
- `Dim_Course`: Type 1 overwrite of descriptive attributes.
- `Dim_Date`: integer YYYYMMDD key with calendar attributes.
- `Dim_Department`: conformed department lookup.

## Fact grain
- `Fact_Enrollment`: one row per enrollment identifier.
- `Fact_Attendance`: one row per attendance event identifier.
- `Fact_Payment`: one row per payment transaction identifier.
- `Fact_ExamResult`: one row per student exam-result identifier.

Student surrogate keys are looked up against the event date so historical facts retain the correct student dimension version. Fact rows are inserted idempotently by their source business identifiers.

## Governance
`audit.ETL_ErrorLog` captures batch, source, entity, key, error type/message, raw record, timestamp, and process. `audit.Data_Lineage` captures source/accepted/rejected/duplicate counts per batch. `audit.ETL_Watermark` records the maximum observed source update timestamp by source and entity; it is informational because late-arriving rows are still re-scanned.

## Run order
1. Execute `sql/01_create_database_objects.sql`.
2. Execute `sql/02_load_staging_to_warehouse.sql`.
3. Configure `config/settings.json` locally and run `python -m src.etl --entity <entity> --input <file>`.

## Operational assumptions to confirm
Stable source business IDs; ISO-8601 source timestamps; authoritative student change timestamps; source status code mappings; event-date interpretation; currency policy; late-arriving correction policy; SQL Server permissions; data retention and privacy controls. Test on a non-production database before scheduling.
