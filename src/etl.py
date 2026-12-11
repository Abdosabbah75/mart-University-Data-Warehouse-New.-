"""JSON -> SQL Server staging and dimensional warehouse ETL."""
from __future__ import annotations
import argparse, hashlib, json, uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from management.data_quality.validation import validate_record
from management.data_quality.duplicate_detection import split_duplicates
from src.config import load_config
from src.db import connect

SPECS = {
 "student": ("students","Student","student_id",("student_id","first_name","last_name","email","department")),
 "course": ("courses","Course","course_id",("course_id","course_name","department","credits")),
 "enrollment": ("enrollments","Enrollment","enrollment_id",("enrollment_id","student_id","course_id","enrollment_date","status")),
 "attendance": ("attendance","Attendance","attendance_id",("attendance_id","student_id","course_id","attendance_date","attendance_status")),
 "payment": ("payments","Payment","payment_id",("payment_id","student_id","payment_date","amount","currency","payment_status")),
 "exam_result": ("exam_results","ExamResult","exam_result_id",("exam_result_id","student_id","course_id","exam_name","exam_date","score","max_score")),
}
DB_COLUMNS = {
 "student": ("StudentID","FirstName","LastName","Email","Department"),
 "course": ("CourseID","CourseName","Department","Credits"),
 "enrollment": ("EnrollmentID","StudentID","CourseID","EnrollmentDate","Status"),
 "attendance": ("AttendanceID","StudentID","CourseID","AttendanceDate","AttendanceStatus"),
 "payment": ("PaymentID","StudentID","PaymentDate","Amount","Currency","PaymentStatus"),
 "exam_result": ("ExamResultID","StudentID","CourseID","ExamName","ExamDate","Score","MaxScore"),
}
def read_records(path: Path, collection: str) -> list[dict[str, Any]]:
    payload=json.loads(path.read_text(encoding="utf-8"))
    rows=payload.get(collection,[]) if isinstance(payload,dict) else payload
    if not isinstance(rows,list) or any(not isinstance(r,dict) for r in rows):
        raise ValueError(f"JSON must be a list of objects or an object containing '{collection}'")
    return rows
def parse_updated(value):
    if not value: return None
    parsed=datetime.fromisoformat(str(value).replace("Z","+00:00"))
    if parsed.tzinfo: parsed=parsed.astimezone(timezone.utc).replace(tzinfo=None)
    return parsed
def digest(row):
    raw=json.dumps(row,sort_keys=True,ensure_ascii=False,separators=(",",":"),default=str)
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()
def run(entity: str,input_path: Path,source_name: str,load_warehouse: bool=True) -> dict[str,int]:
    entity=entity.lower()
    if entity not in SPECS: raise ValueError(f"Unsupported entity: {entity}")
    collection,table,key_field,fields=SPECS[entity]
    records=read_records(input_path,collection)
    valid=[]; rejected=[]
    for row in records:
        errors=validate_record(entity,row)
        if errors: rejected.append((row,errors))
        else: valid.append(row)
    valid,duplicates=split_duplicates(entity,valid)
    batch_id=str(uuid.uuid4()); config=load_config(); conn=connect(config)
    inserted=0; started=datetime.now(timezone.utc).replace(tzinfo=None)
    try:
        cur=conn.cursor()
        cur.execute("SELECT LastSuccessfulUpdatedAt FROM audit.ETL_Watermark WHERE SourceSystem=? AND EntityName=?",source_name,entity)
        watermark_row=cur.fetchone(); watermark=watermark_row[0] if watermark_row else None
        # Re-scan the feed and use the staging unique key/hash for idempotency.
        # This deliberately accepts late-arriving source updates whose timestamp is
        # older than the high watermark; the watermark is operational metadata only.
        candidates=[(row,parse_updated(row.get("updated_at"))) for row in valid]
        dbcols=DB_COLUMNS[entity]
        for row,updated in candidates:
            row_hash=digest(row); key=str(row[key_field])
            values=[row.get(f) for f in fields]
            placeholders=",".join("?" for _ in range(len(dbcols)+4))
            statement=f"""IF NOT EXISTS (SELECT 1 FROM stg.{table} WHERE {dbcols[0]}=? AND SourceSystem=? AND RecordHash=?)
                INSERT INTO stg.{table} ({','.join(dbcols)},SourceSystem,SourceUpdatedAt,BatchID,RecordHash)
                VALUES ({placeholders})"""
            cur.execute(f"SELECT 1 FROM stg.{table} WHERE {dbcols[0]}=? AND SourceSystem=? AND RecordHash=?",key,source_name,row_hash)
            if cur.fetchone() is None:
                cur.execute(statement,key,source_name,row_hash,*values,source_name,updated,batch_id,row_hash)
                inserted += 1
        for row,errors in rejected:
            cur.execute("""INSERT INTO audit.ETL_ErrorLog(BatchID,SourceName,EntityName,RecordKey,ErrorType,ErrorMessage,RawRecord,ProcessName)
                VALUES(?,?,?,?,?,?,?,?)""",batch_id,source_name,entity,str(row.get(key_field,"")),"VALIDATION","; ".join(errors),json.dumps(row,ensure_ascii=False,default=str),"src.etl")
        for row,reason in duplicates:
            cur.execute("""INSERT INTO audit.ETL_ErrorLog(BatchID,SourceName,EntityName,RecordKey,ErrorType,ErrorMessage,RawRecord,ProcessName)
                VALUES(?,?,?,?,?,?,?,?)""",batch_id,source_name,entity,str(row.get(key_field,"")),"DUPLICATE",reason,json.dumps(row,ensure_ascii=False,default=str),"src.etl")
        cur.execute("""INSERT INTO audit.Data_Lineage(BatchID,SourceSystem,EntityName,SourceRecordCount,AcceptedRecordCount,RejectedRecordCount,DuplicateRecordCount,StartedAt,CompletedAt)
            VALUES(?,?,?,?,?,?,?,?,SYSUTCDATETIME())""",batch_id,source_name,entity,len(records),inserted,len(rejected),len(duplicates),started)
        timestamps=[updated for _,updated in candidates if updated is not None]
        if timestamps:
            latest=max(timestamps)
            cur.execute("""MERGE audit.ETL_Watermark AS t USING (SELECT ? SourceSystem, ? EntityName) s
                ON t.SourceSystem=s.SourceSystem AND t.EntityName=s.EntityName
                WHEN MATCHED THEN UPDATE SET LastSuccessfulUpdatedAt=CASE WHEN t.LastSuccessfulUpdatedAt IS NULL OR t.LastSuccessfulUpdatedAt<? THEN ? ELSE t.LastSuccessfulUpdatedAt END,LastSuccessfulBatchID=?,UpdatedAt=SYSUTCDATETIME()
                WHEN NOT MATCHED THEN INSERT(SourceSystem,EntityName,LastSuccessfulUpdatedAt,LastSuccessfulBatchID) VALUES(?,?,?,?);""",
                source_name,entity,latest,latest,batch_id,source_name,entity,latest,batch_id)
        if load_warehouse:
            cur.execute("EXEC dw.usp_LoadWarehouse")
        conn.commit()
        return {"received":len(records),"staged":inserted,"rejected":len(rejected),"duplicates":len(duplicates),"warehouse_load_requested":int(load_warehouse)}
    except Exception:
        conn.rollback(); raise
    finally:
        conn.close()
def main():
    parser=argparse.ArgumentParser(description="Load a university JSON feed into staging and the dimensional warehouse")
    parser.add_argument("--entity",required=True,choices=sorted(SPECS))
    parser.add_argument("--input",required=True,type=Path)
    parser.add_argument("--source-name",default="university-json")
    parser.add_argument("--staging-only",action="store_true",help="Do not execute the dimensional warehouse load procedure")
    args=parser.parse_args()
    print(json.dumps(run(args.entity,args.input,args.source_name,not args.staging_only),indent=2))
if __name__=="__main__": main()
