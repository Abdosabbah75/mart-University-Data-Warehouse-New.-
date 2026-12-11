# Synthetic sample data

All records in this folder are fictional test data. Email addresses use the reserved `example.edu` domain. Do not replace them with real student personal data in a public repository.

## Included records

| Feed | Records | Relationship |
|---|---:|---|
| students.json | 700 | Student business keys 1001-1700 |
| courses.json | 6 | CS101, CS202, DB201, IS210, IS305, BUS110 |
| enrollments.json | 700 | One enrollment per student |
| attendance.json | 1,400 | Two attendance events per student |
| payments.json | 700 | One payment per student |
| exam_results.json | 700 | One exam result per student |

**Total: 4,206 synthetic records.** All student and course references resolve to records in the included feeds. Student versions are effective from August 2026, before the September-November 2026 fact events, so the initial dimensional load can resolve student surrogate keys. Dates, names, amounts, and grades are illustrative only and do not represent a real university.

## Rebuild the warehouse from these feeds

Run the SQL scripts in the order shown in the root README, then execute the six ETL commands there or use `scripts/run_sample_etl.ps1`. The Python ETL loads each feed to staging and invokes `dw.usp_LoadWarehouse` to populate dimensions and facts.
