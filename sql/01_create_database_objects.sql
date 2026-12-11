/* Run in the target SQL Server database. Create the database separately if needed. */
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'stg') EXEC('CREATE SCHEMA stg');
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'dw') EXEC('CREATE SCHEMA dw');
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'audit') EXEC('CREATE SCHEMA audit');
GO

IF OBJECT_ID('stg.Student', 'U') IS NULL
BEGIN
    CREATE TABLE stg.Student (
        StagingStudentKey BIGINT IDENTITY(1,1) PRIMARY KEY,
        StudentID INT NOT NULL,
        FirstName NVARCHAR(100) NOT NULL,
        LastName NVARCHAR(100) NOT NULL,
        Email NVARCHAR(255) NOT NULL,
        DepartmentName NVARCHAR(150) NOT NULL,
        SourceSystem NVARCHAR(100) NOT NULL,
        BatchID UNIQUEIDENTIFIER NOT NULL,
        SourceUpdatedAt DATETIME2 NULL,
        LoadedAt DATETIME2 NOT NULL CONSTRAINT DF_stg_Student_LoadedAt DEFAULT SYSUTCDATETIME()
    );
END;
GO

IF OBJECT_ID('dw.Dim_Student', 'U') IS NULL
BEGIN
    CREATE TABLE dw.Dim_Student (
        StudentKey INT IDENTITY(1,1) PRIMARY KEY,
        StudentID INT NOT NULL,
        FirstName NVARCHAR(100) NOT NULL,
        LastName NVARCHAR(100) NOT NULL,
        Email NVARCHAR(255) NOT NULL,
        DepartmentName NVARCHAR(150) NOT NULL,
        EffectiveFrom DATETIME2 NOT NULL,
        EffectiveTo DATETIME2 NOT NULL,
        IsCurrent BIT NOT NULL,
        VersionNumber INT NOT NULL
    );
    CREATE UNIQUE INDEX UX_Dim_Student_Current
        ON dw.Dim_Student(StudentID) WHERE IsCurrent = 1;
END;
GO

IF OBJECT_ID('dw.Dim_Course', 'U') IS NULL
BEGIN
    CREATE TABLE dw.Dim_Course (
        CourseKey INT IDENTITY(1,1) PRIMARY KEY,
        CourseID INT NOT NULL UNIQUE,
        CourseName NVARCHAR(200) NOT NULL,
        DepartmentName NVARCHAR(150) NULL
    );
END;
GO

IF OBJECT_ID('dw.Dim_Date', 'U') IS NULL
BEGIN
    CREATE TABLE dw.Dim_Date (
        DateKey INT PRIMARY KEY,
        FullDate DATE NOT NULL UNIQUE,
        [Year] SMALLINT NOT NULL,
        [Month] TINYINT NOT NULL,
        [Day] TINYINT NOT NULL
    );
END;
GO

IF OBJECT_ID('dw.Fact_Enrollment', 'U') IS NULL
BEGIN
    CREATE TABLE dw.Fact_Enrollment (
        EnrollmentKey BIGINT IDENTITY(1,1) PRIMARY KEY,
        StudentKey INT NOT NULL,
        CourseKey INT NOT NULL,
        EnrollmentDateKey INT NOT NULL,
        Grade DECIMAL(5,2) NULL,
        SourceEnrollmentID NVARCHAR(100) NOT NULL,
        CONSTRAINT FK_FactEnrollment_Student FOREIGN KEY (StudentKey) REFERENCES dw.Dim_Student(StudentKey),
        CONSTRAINT FK_FactEnrollment_Course FOREIGN KEY (CourseKey) REFERENCES dw.Dim_Course(CourseKey),
        CONSTRAINT FK_FactEnrollment_Date FOREIGN KEY (EnrollmentDateKey) REFERENCES dw.Dim_Date(DateKey)
    );
END;
GO

IF OBJECT_ID('audit.ETL_ErrorLog', 'U') IS NULL
BEGIN
    CREATE TABLE audit.ETL_ErrorLog (
        ErrorID BIGINT IDENTITY(1,1) PRIMARY KEY,
        BatchID UNIQUEIDENTIFIER NOT NULL,
        SourceName NVARCHAR(100) NOT NULL,
        RecordKey NVARCHAR(100) NULL,
        ErrorMessage NVARCHAR(2000) NOT NULL,
        RawRecord NVARCHAR(MAX) NULL,
        LoggedAt DATETIME2 NOT NULL CONSTRAINT DF_ETL_ErrorLog_LoggedAt DEFAULT SYSUTCDATETIME()
    );
END;
GO

IF OBJECT_ID('audit.Data_Lineage', 'U') IS NULL
BEGIN
    CREATE TABLE audit.Data_Lineage (
        LineageID BIGINT IDENTITY(1,1) PRIMARY KEY,
        BatchID UNIQUEIDENTIFIER NOT NULL,
        SourceName NVARCHAR(100) NOT NULL,
        SourceRecordCount INT NOT NULL,
        AcceptedRecordCount INT NOT NULL,
        RejectedRecordCount INT NOT NULL,
        LoadCompletedAt DATETIME2 NOT NULL
    );
END;
GO
