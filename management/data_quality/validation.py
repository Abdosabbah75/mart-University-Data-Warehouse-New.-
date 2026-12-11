"""Entity-aware validation for university source feeds."""
from __future__ import annotations
import re
from datetime import date
from decimal import Decimal, InvalidOperation
from typing import Any

EMAIL = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")
REQUIRED = {
 "student": ("student_id","first_name","last_name"),
 "course": ("course_id","course_name"),
 "enrollment": ("enrollment_id","student_id","course_id","enrollment_date"),
 "attendance": ("attendance_id","student_id","course_id","attendance_date","attendance_status"),
 "payment": ("payment_id","student_id","payment_date","amount","currency","payment_status"),
 "exam_result": ("exam_result_id","student_id","course_id","exam_name","exam_date","score","max_score"),
}
DATE_FIELDS={"enrollment":"enrollment_date","attendance":"attendance_date","payment":"payment_date","exam_result":"exam_date"}

def validate_record(entity: str, row: dict[str, Any]) -> list[str]:
    entity=entity.lower()
    if entity not in REQUIRED: return [f"Unsupported entity: {entity}"]
    errors=[f"{f} is required" for f in REQUIRED[entity] if row.get(f) is None or str(row[f]).strip()==""]
    if entity=="student" and row.get("email") and not EMAIL.match(str(row["email"]).strip()):
        errors.append("email has invalid format")
    field=DATE_FIELDS.get(entity)
    if field and row.get(field):
        try: date.fromisoformat(str(row[field])[:10])
        except ValueError: errors.append(f"{field} must be YYYY-MM-DD")
    numeric={"payment":("amount",),"course":("credits",),"exam_result":("score","max_score")}
    for f in numeric.get(entity,()):
        if row.get(f) is not None:
            try: Decimal(str(row[f]))
            except InvalidOperation: errors.append(f"{f} must be numeric")
    if entity=="payment" and row.get("amount") is not None:
        try:
            if Decimal(str(row["amount"]))<0: errors.append("amount cannot be negative")
        except InvalidOperation: pass
    if entity=="course" and row.get("credits") is not None:
        try:
            if Decimal(str(row["credits"]))<=0: errors.append("credits must be positive")
        except InvalidOperation: pass
    if entity=="exam_result" and all(row.get(k) is not None for k in ("score","max_score")):
        try:
            score,maximum=Decimal(str(row["score"])),Decimal(str(row["max_score"]))
            if maximum<=0 or score<0 or score>maximum: errors.append("score must be between 0 and a positive max_score")
        except InvalidOperation: pass
    return errors
