/* Load all staged university records into the Star Schema.
   Student attributes use SCD Type 2; fact rows resolve the student version
   effective on the business event date. Execute after 01_create_database_objects.sql. */
CREATE OR ALTER PROCEDURE dw.usp_LoadWarehouse
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;

 /* Department dimension (conformed across student and course sources). */
 INSERT INTO dw.Dim_Department(DepartmentName)
 SELECT DISTINCT x.Department FROM (
   SELECT NULLIF(LTRIM(RTRIM(Department)),'') Department FROM stg.Student
   UNION SELECT NULLIF(LTRIM(RTRIM(Department)),'') FROM stg.Course
 ) x
 WHERE x.Department IS NOT NULL
 AND NOT EXISTS(SELECT 1 FROM dw.Dim_Department d WHERE d.DepartmentName=x.Department);

 /* Student SCD Type 2. Process all unseen versions in source-time order.
    Late-arriving versions are inserted into their effective interval. */
 DECLARE @sid nvarchar(50),@fn nvarchar(100),@ln nvarchar(100),@email nvarchar(255),
         @dept nvarchar(150),@effective datetime2,@hash char(64),@next datetime2,
         @prevkey int,@currentkey int;
 DECLARE student_cursor CURSOR LOCAL FAST_FORWARD FOR
 SELECT s.StudentID,s.FirstName,s.LastName,s.Email,s.Department,
        COALESCE(s.SourceUpdatedAt,s.LoadedAt),
        CONVERT(CHAR(64),HASHBYTES('SHA2_256',CONCAT(s.FirstName,'|',s.LastName,'|',ISNULL(s.Email,''),'|',ISNULL(s.Department,''))),2)
 FROM stg.Student s
 WHERE NOT EXISTS(SELECT 1 FROM dw.Dim_Student d WHERE d.StudentID=s.StudentID
   AND d.RowHash=CONVERT(CHAR(64),HASHBYTES('SHA2_256',CONCAT(s.FirstName,'|',s.LastName,'|',ISNULL(s.Email,''),'|',ISNULL(s.Department,''))),2)
   AND d.EffectiveFrom=COALESCE(s.SourceUpdatedAt,s.LoadedAt))
 ORDER BY s.StudentID,COALESCE(s.SourceUpdatedAt,s.LoadedAt),s.StageID;
 OPEN student_cursor;
 FETCH NEXT FROM student_cursor INTO @sid,@fn,@ln,@email,@dept,@effective,@hash;
 WHILE @@FETCH_STATUS=0
 BEGIN
   SELECT @currentkey=NULL,@prevkey=NULL,@next=NULL;
   SELECT @currentkey=StudentKey FROM dw.Dim_Student WHERE StudentID=@sid AND IsCurrent=1;
   SELECT @prevkey=StudentKey FROM dw.Dim_Student
     WHERE StudentID=@sid AND EffectiveFrom<@effective
     AND (EffectiveTo IS NULL OR EffectiveTo>=@effective)
     ORDER BY EffectiveFrom DESC;
   SELECT @next=MIN(EffectiveFrom) FROM dw.Dim_Student WHERE StudentID=@sid AND EffectiveFrom>@effective;

   IF @currentkey IS NULL
   BEGIN
     INSERT INTO dw.Dim_Student(StudentID,FirstName,LastName,Email,Department,EffectiveFrom,EffectiveTo,IsCurrent,RowHash)
     VALUES(@sid,@fn,@ln,@email,@dept,@effective,@next,CASE WHEN @next IS NULL THEN 1 ELSE 0 END,@hash);
   END
   ELSE IF @effective>(SELECT EffectiveFrom FROM dw.Dim_Student WHERE StudentKey=@currentkey)
   BEGIN
     IF EXISTS(SELECT 1 FROM dw.Dim_Student WHERE StudentKey=@currentkey AND RowHash<>@hash)
     BEGIN
       UPDATE dw.Dim_Student SET EffectiveTo=@effective,IsCurrent=0 WHERE StudentKey=@currentkey;
       INSERT INTO dw.Dim_Student(StudentID,FirstName,LastName,Email,Department,EffectiveFrom,EffectiveTo,IsCurrent,RowHash)
       VALUES(@sid,@fn,@ln,@email,@dept,@effective,NULL,1,@hash);
     END
   END
   ELSE IF @effective<(SELECT EffectiveFrom FROM dw.Dim_Student WHERE StudentKey=@currentkey)
   BEGIN
     /* Late-arriving version: preserve it as a closed historical interval. */
     SELECT @next=MIN(EffectiveFrom) FROM dw.Dim_Student WHERE StudentID=@sid AND EffectiveFrom>@effective;
     IF @next IS NOT NULL
     BEGIN
       UPDATE dw.Dim_Student SET EffectiveTo=@effective
       WHERE StudentID=@sid AND IsCurrent=0 AND EffectiveTo=@next;
       INSERT INTO dw.Dim_Student(StudentID,FirstName,LastName,Email,Department,EffectiveFrom,EffectiveTo,IsCurrent,RowHash)
       VALUES(@sid,@fn,@ln,@email,@dept,@effective,@next,0,@hash);
     END
   END;
   FETCH NEXT FROM student_cursor INTO @sid,@fn,@ln,@email,@dept,@effective,@hash;
 END;
 CLOSE student_cursor; DEALLOCATE student_cursor;

 /* Course dimension is Type 1: latest staged attributes replace prior values. */
 ;WITH latest AS (
   SELECT *,ROW_NUMBER() OVER(PARTITION BY CourseID ORDER BY COALESCE(SourceUpdatedAt,LoadedAt) DESC,StageID DESC) rn
   FROM stg.Course
 )
 UPDATE d SET CourseName=s.CourseName,Department=s.Department,Credits=s.Credits
 FROM dw.Dim_Course d JOIN latest s ON s.CourseID=d.CourseID AND s.rn=1;
 ;WITH latest AS (
   SELECT *,ROW_NUMBER() OVER(PARTITION BY CourseID ORDER BY COALESCE(SourceUpdatedAt,LoadedAt) DESC,StageID DESC) rn
   FROM stg.Course
 )
 INSERT INTO dw.Dim_Course(CourseID,CourseName,Department,Credits)
 SELECT s.CourseID,s.CourseName,s.Department,s.Credits FROM latest s
 WHERE s.rn=1 AND NOT EXISTS(SELECT 1 FROM dw.Dim_Course d WHERE d.CourseID=s.CourseID);

 /* Date dimension is generated for every event date currently in staging. */
 ;WITH dates AS (
   SELECT EnrollmentDate EventDate FROM stg.Enrollment
   UNION SELECT AttendanceDate FROM stg.Attendance
   UNION SELECT PaymentDate FROM stg.Payment
   UNION SELECT ExamDate FROM stg.ExamResult
 )
 INSERT INTO dw.Dim_Date(DateKey,FullDate,[Year],[Quarter],[Month],[Day])
 SELECT CONVERT(int,CONVERT(char(8),d.EventDate,112)),d.EventDate,YEAR(d.EventDate),DATEPART(QUARTER,d.EventDate),MONTH(d.EventDate),DAY(d.EventDate)
 FROM dates d WHERE NOT EXISTS(SELECT 1 FROM dw.Dim_Date x WHERE x.FullDate=d.EventDate);

 /* Facts: event-time lookup ensures historical student attributes remain attached. */
 INSERT INTO dw.Fact_Enrollment(EnrollmentID,StudentKey,CourseKey,EnrollmentDateKey,Status)
 SELECT s.EnrollmentID,sd.StudentKey,c.CourseKey,dt.DateKey,s.Status
 FROM stg.Enrollment s
 JOIN dw.Dim_Course c ON c.CourseID=s.CourseID
 JOIN dw.Dim_Date dt ON dt.FullDate=s.EnrollmentDate
 JOIN dw.Dim_Student sd ON sd.StudentID=s.StudentID
   AND CAST(s.EnrollmentDate AS datetime2)>=sd.EffectiveFrom
   AND (sd.EffectiveTo IS NULL OR CAST(s.EnrollmentDate AS datetime2)<sd.EffectiveTo)
 WHERE NOT EXISTS(SELECT 1 FROM dw.Fact_Enrollment f WHERE f.EnrollmentID=s.EnrollmentID);

 INSERT INTO dw.Fact_Attendance(AttendanceID,StudentKey,CourseKey,AttendanceDateKey,AttendanceStatus)
 SELECT s.AttendanceID,sd.StudentKey,c.CourseKey,dt.DateKey,s.AttendanceStatus
 FROM stg.Attendance s JOIN dw.Dim_Course c ON c.CourseID=s.CourseID
 JOIN dw.Dim_Date dt ON dt.FullDate=s.AttendanceDate
 JOIN dw.Dim_Student sd ON sd.StudentID=s.StudentID
   AND CAST(s.AttendanceDate AS datetime2)>=sd.EffectiveFrom
   AND (sd.EffectiveTo IS NULL OR CAST(s.AttendanceDate AS datetime2)<sd.EffectiveTo)
 WHERE NOT EXISTS(SELECT 1 FROM dw.Fact_Attendance f WHERE f.AttendanceID=s.AttendanceID);

 INSERT INTO dw.Fact_Payment(PaymentID,StudentKey,PaymentDateKey,Amount,Currency,PaymentStatus)
 SELECT s.PaymentID,sd.StudentKey,dt.DateKey,s.Amount,s.Currency,s.PaymentStatus
 FROM stg.Payment s JOIN dw.Dim_Date dt ON dt.FullDate=s.PaymentDate
 JOIN dw.Dim_Student sd ON sd.StudentID=s.StudentID
   AND CAST(s.PaymentDate AS datetime2)>=sd.EffectiveFrom
   AND (sd.EffectiveTo IS NULL OR CAST(s.PaymentDate AS datetime2)<sd.EffectiveTo)
 WHERE NOT EXISTS(SELECT 1 FROM dw.Fact_Payment f WHERE f.PaymentID=s.PaymentID);

 INSERT INTO dw.Fact_ExamResult(ExamResultID,StudentKey,CourseKey,ExamDateKey,ExamName,Score,MaxScore)
 SELECT s.ExamResultID,sd.StudentKey,c.CourseKey,dt.DateKey,s.ExamName,s.Score,s.MaxScore
 FROM stg.ExamResult s JOIN dw.Dim_Course c ON c.CourseID=s.CourseID
 JOIN dw.Dim_Date dt ON dt.FullDate=s.ExamDate
 JOIN dw.Dim_Student sd ON sd.StudentID=s.StudentID
   AND CAST(s.ExamDate AS datetime2)>=sd.EffectiveFrom
   AND (sd.EffectiveTo IS NULL OR CAST(s.ExamDate AS datetime2)<sd.EffectiveTo)
 WHERE NOT EXISTS(SELECT 1 FROM dw.Fact_ExamResult f WHERE f.ExamResultID=s.ExamResultID);

 /* Make unresolved business-key relationships visible instead of silently losing them. */
 INSERT INTO audit.ETL_ErrorLog(BatchID,SourceName,EntityName,RecordKey,ErrorType,ErrorMessage,RawRecord,ProcessName)
 SELECT s.BatchID,s.SourceSystem,'enrollment',s.EnrollmentID,'REFERENTIAL_INTEGRITY','Enrollment could not resolve student/course/date in the dimensional model',NULL,'dw.usp_LoadWarehouse'
 FROM stg.Enrollment s
 WHERE NOT EXISTS(SELECT 1 FROM dw.Fact_Enrollment f WHERE f.EnrollmentID=s.EnrollmentID)
 AND NOT EXISTS(SELECT 1 FROM audit.ETL_ErrorLog e WHERE e.BatchID=s.BatchID AND e.RecordKey=s.EnrollmentID AND e.ProcessName='dw.usp_LoadWarehouse');
 INSERT INTO audit.ETL_ErrorLog(BatchID,SourceName,EntityName,RecordKey,ErrorType,ErrorMessage,RawRecord,ProcessName)
 SELECT s.BatchID,s.SourceSystem,'attendance',s.AttendanceID,'REFERENTIAL_INTEGRITY','Attendance could not resolve student/course/date in the dimensional model',NULL,'dw.usp_LoadWarehouse'
 FROM stg.Attendance s
 WHERE NOT EXISTS(SELECT 1 FROM dw.Fact_Attendance f WHERE f.AttendanceID=s.AttendanceID)
 AND NOT EXISTS(SELECT 1 FROM audit.ETL_ErrorLog e WHERE e.BatchID=s.BatchID AND e.RecordKey=s.AttendanceID AND e.ProcessName='dw.usp_LoadWarehouse');
 INSERT INTO audit.ETL_ErrorLog(BatchID,SourceName,EntityName,RecordKey,ErrorType,ErrorMessage,RawRecord,ProcessName)
 SELECT s.BatchID,s.SourceSystem,'payment',s.PaymentID,'REFERENTIAL_INTEGRITY','Payment could not resolve student/date in the dimensional model',NULL,'dw.usp_LoadWarehouse'
 FROM stg.Payment s
 WHERE NOT EXISTS(SELECT 1 FROM dw.Fact_Payment f WHERE f.PaymentID=s.PaymentID)
 AND NOT EXISTS(SELECT 1 FROM audit.ETL_ErrorLog e WHERE e.BatchID=s.BatchID AND e.RecordKey=s.PaymentID AND e.ProcessName='dw.usp_LoadWarehouse');
 INSERT INTO audit.ETL_ErrorLog(BatchID,SourceName,EntityName,RecordKey,ErrorType,ErrorMessage,RawRecord,ProcessName)
 SELECT s.BatchID,s.SourceSystem,'exam_result',s.ExamResultID,'REFERENTIAL_INTEGRITY','Exam result could not resolve student/course/date in the dimensional model',NULL,'dw.usp_LoadWarehouse'
 FROM stg.ExamResult s
 WHERE NOT EXISTS(SELECT 1 FROM dw.Fact_ExamResult f WHERE f.ExamResultID=s.ExamResultID)
 AND NOT EXISTS(SELECT 1 FROM audit.ETL_ErrorLog e WHERE e.BatchID=s.BatchID AND e.RecordKey=s.ExamResultID AND e.ProcessName='dw.usp_LoadWarehouse');
END;
GO
