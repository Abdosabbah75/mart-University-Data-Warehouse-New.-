# Synthetic sample data

All records in this folder are fictional test data. Email addresses use the reserved `example.edu` domain. Do not replace them with real student personal data in a public repository.

## Included records

| Feed | Records | Relationship |
|---|---:|---|
| students.json | 12 | Student business keys 1001-1012 |
| courses.json | 6 | CS101, CS202, DB201, IS210, IS305, BUS110 |
| enrollments.json | 12 | One enrollment per sample student |
| attendance.json | 24 | Two attendance events per sample student |
| payments.json | 12 | One payment per sample student |
| exam_results.json | 12 | One result per sample student |

All foreign keys point to an included student or course. Student versions are effective from August 2026, before the September-November 2026 fact events, so the initial dimensional load can resolve the correct student surrogate keys. Dates and values are illustrative only and do not represent a real university.

## Rebuild the warehouse from these feeds

Run SQL scripts in the order shown in the root README, then execute the six ETL commands there. The Python ETL loads each feed to staging and invokes `dw.usp_LoadWarehouse` to populate dimensions and facts.
