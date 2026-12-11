"""Within-batch duplicate detection using stable business identifiers."""
KEYS={"student":"student_id","course":"course_id","enrollment":"enrollment_id","attendance":"attendance_id","payment":"payment_id","exam_result":"exam_result_id"}
def split_duplicates(entity, rows):
    key_field=KEYS[entity]
    seen=set(); unique=[]; duplicates=[]
    for row in rows:
        key=str(row.get(key_field,"")).strip()
        if key in seen: duplicates.append((row,f"Duplicate {key_field}: {key}"))
        else: seen.add(key); unique.append(row)
    return unique,duplicates
