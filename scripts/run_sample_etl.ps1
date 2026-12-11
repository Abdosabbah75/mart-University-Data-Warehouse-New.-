$ErrorActionPreference = "Stop"

# Run from the repository root after SQL setup and config/settings.json creation.
$feeds = @(
    @{ Entity = "student"; Path = "sample_data/students.json" },
    @{ Entity = "course"; Path = "sample_data/courses.json" },
    @{ Entity = "enrollment"; Path = "sample_data/enrollments.json" },
    @{ Entity = "attendance"; Path = "sample_data/attendance.json" },
    @{ Entity = "payment"; Path = "sample_data/payments.json" },
    @{ Entity = "exam_result"; Path = "sample_data/exam_results.json" }
)

foreach ($feed in $feeds) {
    Write-Host "Loading $($feed.Entity)..."
    python -m src.etl --entity $feed.Entity --input $feed.Path
    if ($LASTEXITCODE -ne 0) {
        throw "ETL failed for $($feed.Entity) (exit code $LASTEXITCODE)"
    }
}

Write-Host "All six synthetic feeds loaded successfully."
