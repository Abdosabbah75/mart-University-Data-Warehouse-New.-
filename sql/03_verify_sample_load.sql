/* Post-load acceptance checks for the 700-student synthetic dataset. */
SET NOCOUNT ON;
DECLARE @checks TABLE(CheckName nvarchar(100),ActualCount bigint,ExpectedCount bigint);
INSERT INTO @checks VALUES
('Students in dimension', (SELECT COUNT(*) FROM dw.Dim_Student WHERE IsCurrent=1),700),
('Course dimension',(SELECT COUNT(*) FROM dw.Dim_Course),6),
('Enrollment facts',(SELECT COUNT(*) FROM dw.Fact_Enrollment),700),
('Attendance facts',(SELECT COUNT(*) FROM dw.Fact_Attendance),1400),
('Payment facts',(SELECT COUNT(*) FROM dw.Fact_Payment),700),
('Exam result facts',(SELECT COUNT(*) FROM dw.Fact_ExamResult),700),
('Staged students',(SELECT COUNT(DISTINCT StudentID) FROM stg.Student),700),
('Staged enrollments',(SELECT COUNT(*) FROM stg.Enrollment),700),
('Staged attendance',(SELECT COUNT(*) FROM stg.Attendance),1400),
('Staged payments',(SELECT COUNT(*) FROM stg.Payment),700),
('Staged exam results',(SELECT COUNT(*) FROM stg.ExamResult),700);
SELECT CheckName,ActualCount,ExpectedCount,
       CASE WHEN ActualCount=ExpectedCount THEN 'PASS' ELSE 'FAIL' END AS Result
FROM @checks ORDER BY CheckName;
IF EXISTS(SELECT 1 FROM @checks WHERE ActualCount<>ExpectedCount)
    THROW 51000,'Warehouse count verification failed. Review ETL logs and fact resolution.',1;
IF EXISTS (
 SELECT 1 FROM audit.ETL_ErrorLog
 WHERE ErrorType='REFERENTIAL_INTEGRITY'
)
BEGIN
 SELECT EntityName,ErrorType,COUNT(*) AS ErrorCount
 FROM audit.ETL_ErrorLog WHERE ErrorType='REFERENTIAL_INTEGRITY'
 GROUP BY EntityName,ErrorType;
 THROW 51001,'Referential-integrity errors exist in the ETL error log.',1;
END;
PRINT 'All 700-student warehouse acceptance checks passed.';
