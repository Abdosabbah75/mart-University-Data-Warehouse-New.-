"""Student JSON ingestion example: validate, de-duplicate, stage, and audit."""
from __future__ import annotations

import argparse
import json
import uuid
from pathlib import Path
from typing import Any

from src.config import load_config
from src.db import connect
from src.lineage import log_error, log_lineage
from src.validation import remove_duplicate_students, split_valid_and_invalid


def read_json(path: Path) -> list[dict[str, Any]]:
    with path.open("r", encoding="utf-8") as handle:
        payload = json.load(handle)
    if isinstance(payload, dict):
        payload = payload.get("students", [])
    if not isinstance(payload, list):
        raise ValueError("Input JSON must be a list or an object with a 'students' list")
    return payload


def run(input_path: Path, source_name: str) -> None:
    config = load_config()
    records = read_json(input_path)
    valid, invalid = split_valid_and_invalid(records)
    valid, duplicates = remove_duplicate_students(valid)
    batch_id = str(uuid.uuid4())

    connection = connect(config)
    try:
        cursor = connection.cursor()
        for record, errors in invalid:
            log_error(cursor, batch_id=batch_id, source_name=source_name,
                      record=record, message="; ".join(errors))
        for record in duplicates:
            log_error(cursor, batch_id=batch_id, source_name=source_name,
                      record=record, message="Duplicate student_id in input batch")

        for record in valid:
            cursor.execute(
                """
                INSERT INTO stg.Student
                    (StudentID, FirstName, LastName, Email, DepartmentName,
                     SourceSystem, BatchID, SourceUpdatedAt)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                int(record["student_id"]), record["first_name"].strip(),
                record["last_name"].strip(), record["email"].strip(),
                record["department"].strip(), source_name, batch_id,
                record.get("updated_at"),
            )

        log_lineage(
            cursor, batch_id=batch_id, source_name=source_name,
            source_count=len(records), valid_count=len(valid),
            rejected_count=len(invalid) + len(duplicates),
        )
        connection.commit()
        print(
            f"Batch {batch_id}: received={len(records)}, "
            f"staged={len(valid)}, rejected={len(invalid) + len(duplicates)}"
        )
    except Exception:
        connection.rollback()
        raise
    finally:
        connection.close()


def main() -> None:
    parser = argparse.ArgumentParser(description="Load student JSON into the warehouse staging area")
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--source-name", default="student-json")
    args = parser.parse_args()
    run(args.input, args.source_name)


if __name__ == "__main__":
    main()
