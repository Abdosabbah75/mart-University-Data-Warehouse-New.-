"""Audit helpers for ETL lineage and rejected records."""
from __future__ import annotations

import json
from typing import Any


def log_error(cursor: Any, *, batch_id: str, source_name: str,
              record: dict[str, Any], message: str) -> None:
    cursor.execute(
        """
        INSERT INTO audit.ETL_ErrorLog
            (BatchID, SourceName, RecordKey, ErrorMessage, RawRecord)
        VALUES (?, ?, ?, ?, ?)
        """,
        batch_id, source_name, str(record.get("student_id", "")),
        message, json.dumps(record, ensure_ascii=False, default=str),
    )


def log_lineage(cursor: Any, *, batch_id: str, source_name: str,
                source_count: int, valid_count: int, rejected_count: int) -> None:
    cursor.execute(
        """
        INSERT INTO audit.Data_Lineage
            (BatchID, SourceName, SourceRecordCount, AcceptedRecordCount,
             RejectedRecordCount, LoadCompletedAt)
        VALUES (?, ?, ?, ?, ?, SYSUTCDATETIME())
        """,
        batch_id, source_name, source_count, valid_count, rejected_count,
    )
