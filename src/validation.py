"""Small, deterministic data-quality checks for incoming student records."""
from __future__ import annotations

import re
from typing import Any

EMAIL_RE = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")


def validate_student(record: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    for field in ("student_id", "first_name", "last_name", "email", "department"):
        value = record.get(field)
        if value is None or str(value).strip() == "":
            errors.append(f"{field} is required")

    email = str(record.get("email", "")).strip()
    if email and not EMAIL_RE.match(email):
        errors.append("email has an invalid format")

    if record.get("student_id") is not None:
        try:
            if int(record["student_id"]) <= 0:
                errors.append("student_id must be a positive integer")
        except (TypeError, ValueError):
            errors.append("student_id must be an integer")

    return errors


def split_valid_and_invalid(
    records: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], list[tuple[dict[str, Any], list[str]]]]:
    valid: list[dict[str, Any]] = []
    invalid: list[tuple[dict[str, Any], list[str]]] = []
    for record in records:
        errors = validate_student(record)
        (invalid if errors else valid).append(
            (record, errors) if errors else record
        )
    return valid, invalid


def remove_duplicate_students(
    records: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Keep the first occurrence of each student_id; return kept and duplicates."""
    seen: set[str] = set()
    kept: list[dict[str, Any]] = []
    duplicates: list[dict[str, Any]] = []
    for record in records:
        key = str(record.get("student_id", "")).strip()
        if key in seen:
            duplicates.append(record)
        else:
            seen.add(key)
            kept.append(record)
    return kept, duplicates
