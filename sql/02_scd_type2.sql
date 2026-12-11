/* Example SCD Type 2 load for dw.Dim_Student.
   Run after sql/01_create_database_objects.sql.
   Business key: StudentID. A changed tracked attribute creates a new version. */
SET NOCOUNT ON;
DECLARE @Now DATETIME2 = SYSUTCDATETIME();

;WITH LatestStage AS (
    SELECT *, ROW_NUMBER() OVER (
        PARTITION BY StudentID ORDER BY LoadedAt DESC, StagingStudentKey DESC
    ) AS rn
    FROM stg.Student
)
SELECT StudentID, FirstName, LastName, Email, DepartmentName
INTO #Incoming
FROM LatestStage
WHERE rn = 1;

-- Expire current versions when a tracked attribute has changed.
UPDATE current_row
SET EffectiveTo = DATEADD(SECOND, -1, @Now),
    IsCurrent = 0
FROM dw.Dim_Student AS current_row
JOIN #Incoming AS incoming ON incoming.StudentID = current_row.StudentID
WHERE current_row.IsCurrent = 1
  AND (
      ISNULL(current_row.FirstName, '') <> ISNULL(incoming.FirstName, '') OR
      ISNULL(current_row.LastName, '') <> ISNULL(incoming.LastName, '') OR
      ISNULL(current_row.Email, '') <> ISNULL(incoming.Email, '') OR
      ISNULL(current_row.DepartmentName, '') <> ISNULL(incoming.DepartmentName, '')
  );

-- Insert new business keys and changed versions.
INSERT INTO dw.Dim_Student
    (StudentID, FirstName, LastName, Email, DepartmentName,
     EffectiveFrom, EffectiveTo, IsCurrent, VersionNumber)
SELECT incoming.StudentID, incoming.FirstName, incoming.LastName,
       incoming.Email, incoming.DepartmentName,
       @Now, CONVERT(DATETIME2, '9999-12-31 23:59:59'), 1,
       COALESCE(previous_version.VersionNumber, 0) + 1
FROM #Incoming AS incoming
OUTER APPLY (
    SELECT MAX(VersionNumber) AS VersionNumber
    FROM dw.Dim_Student AS history
    WHERE history.StudentID = incoming.StudentID
) AS previous_version
WHERE NOT EXISTS (
    SELECT 1 FROM dw.Dim_Student AS current_row
    WHERE current_row.StudentID = incoming.StudentID
      AND current_row.IsCurrent = 1
);

DROP TABLE #Incoming;
