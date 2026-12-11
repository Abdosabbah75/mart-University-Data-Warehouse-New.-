"""SQL Server connection helper."""
from __future__ import annotations

from typing import Any

import pyodbc


def connect(config: dict[str, Any]) -> pyodbc.Connection:
    sql = config["sql_server"]
    parts = [
        f"DRIVER={{{sql.get('driver', 'ODBC Driver 18 for SQL Server')}}}",
        f"SERVER={sql['server']}",
        f"DATABASE={sql['database']}",
        f"TrustServerCertificate={'yes' if sql.get('trust_server_certificate', True) else 'no'}",
    ]
    if sql.get("trusted_connection", True):
        parts.append("Trusted_Connection=yes")
    else:
        parts.extend([
            f"UID={sql['username']}",
            f"PWD={sql['password']}",
        ])
    return pyodbc.connect(";".join(parts), autocommit=False)
