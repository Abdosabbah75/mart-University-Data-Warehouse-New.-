# Smart University Data Warehouse - Data Model

## Scope
Integrate students, courses, enrollments, attendance, payments, and exam results using SQL Server, Python, JSON, and a Star Schema. AI and analytics layers are outside this project's scope.

## Staging
The `stg` schema contains Student, Course, Enrollment, Attendance, Payment, and ExamResult landing tables. Rows carry source system, source update time, ETL batch ID, SHA-256 record hash, and load timestamp. A source/business-key/hash uniqueness constraint makes unchanged replays idempotent.

## Star schema and fact grain
Dimensions: `Dim_Student`, `Dim_Course`, `Dim_Date`, `Dim_Department`.
- `Fact_Enrollment`: one row per enrollment identifier.
- `Fact_Attendance`: one row per attendance event identifier.
- `Fact_Payment`: one row per payment transaction identifier.
- `Fact_ExamResult`: one row per student exam-result identifier.

## Governance
`audit.ETL_ErrorLog` captures batch, source, entity, record key, error type/message, raw record, time, and process. `audit.Data_Lineage` captures source/accepted/rejected/duplicate counts per batch. `audit.ETL_Watermark` stores the last successful source update timestamp by source and entity.

## Incremental loading contract
Feeds should provide stable business IDs and ISO-8601 `updated_at` values. Record hashes detect unchanged replays. The loader persists watermarks only after a successful transaction. Snapshot sources without trustworthy update timestamps require a source-specific strategy before scheduling.

## SCD Type 2 - approval gate
The requirement to preserve student history with SCD Type 2 is acknowledged. No SCD2 DDL or load procedure is deployed until the Database Design owner approves the student business key, tracked attributes, effective-date convention, late-arriving changes, and historical fact lookup behavior.
