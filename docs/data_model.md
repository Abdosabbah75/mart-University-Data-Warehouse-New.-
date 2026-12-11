# Data model

## Star schema

The baseline warehouse model uses:

- **Dimensions**: `dw.Dim_Student`, `dw.Dim_Course`, and `dw.Dim_Date`.
- **Fact**: `dw.Fact_Enrollment`, with foreign keys to the dimensions and an optional grade measure.
- **Staging**: `stg.Student`, which preserves the source business key and batch metadata.
- **Audit**: `audit.ETL_ErrorLog` and `audit.Data_Lineage`.

## Grain

The intended grain of `Fact_Enrollment` is one student-course enrollment event. Confirm whether re-enrollments are distinct events and define a stable source enrollment identifier before loading production facts.

## SCD Type 2

`Dim_Student` carries `EffectiveFrom`, `EffectiveTo`, `IsCurrent`, and `VersionNumber`. The SQL example expires the current row and inserts a new version when tracked attributes change. Align the tracked attributes, effective-date convention, and late-arriving record policy with the approved database design before running it in production.
