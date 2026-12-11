"""Entity-aware validation for university source feeds."""
from __future__ import annotations
import re
from datetime import date
from decimal import Decimal, InvalidOperation
from typing import Any

EMAIL=re.compile(r"^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")
REQUIRED={
 "student":("student_id","first_name","last_name"),
 "course":("course_id","course_name"),
 "enrollment":("enrollment_id","student_id","course_id","enrollment_date"),
 "attendance":("attendance_id","student_id","course_id","attendance_date","attendance_status"),
 "payment":("payment_id","student_id","payment_date","amount","currency","payment_status"),
 "exam_result":("exam_result_id","student_id","course_id","exam_name","exam_date","score","max_score"),
}
DATE_FIELDS={"enrollment":"enrollment_date","attendance":"attendance_date","payment":"payment_date","exam_result":"exam_date"}
def _decimal(value: Any) -> Decimal | None:
    try:
        result=Decimal(str(value))
        return result if result.is_finite() else None
    except (InvalidOperation,ValueError,TypeError):
        return None
def validate_record(entity: str,row: dict[str,Any]) -> list[str]:
    entity=entity.lower()
    if entity not in REQUIRED: return [f"Unsupported entity: {entity}"]
    errors=[f"{field} is required" for field in REQUIRED[entity] if row.get(field) is None or str(row[field]).strip()==""]
    for key in ("student_id","course_id","enrollment_id","attendance_id","payment_id","exam_result_id"):
        if key in row and row[key] is not None and not str(row[key]).strip():
            errors.append(f"{key} cannot be blank")
    if entity=="student" and row.get("email") and not EMAIL.fullmatch(str(row["email"]).strip()):
        errors.append("email has invalid format")
    date_field=DATE_FIELDS.get(entity)
    if date_field and row.get(date_field):
        try: date.fromisoformat(str(row[date_field]))
        except (ValueError,TypeError): errors.append(f"{date_field} must be YYYY-MM-DD")
    numeric={"payment":("amount",),"course":("credits",),"exam_result":("score","max_score")}
    for field in numeric.get(entity,()):
        if row.get(field) is not None and _decimal(row[field]) is None:
            errors.append(f"{field} must be a finite number")
    if entity=="payment" and row.get("amount") is not None:
        amount=_decimal(row["amount"])
        if amount is not None and amount<0: errors.append("amount cannot be negative")
    if entity=="payment" and row.get("currency") is not None and len(str(row["currency"]).strip())!=3:
        errors.append("currency must be a 3-letter code")
    if entity=="course" and row.get("credits") is not None:
        credits=_decimal(row["credits"])
        if credits is not None and credits<=0: errors.append("credits must be positive")
    if entity=="exam_result" and all(row.get(k) is not None for k in ("score","max_score")):
        score,maximum=_decimal(row["score"]),_decimal(row["max_score"])
        if score is not None and maximum is not None and (maximum<=0 or score<0 or score>maximum):
            errors.append("score must be between 0 and a positive max_score")
    return errors
