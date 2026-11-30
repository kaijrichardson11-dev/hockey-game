# Runs the tests, the way that works reliably on this PC.
#
#   powershell -File tool\test.ps1                 everything (about 12 minutes)
#   powershell -File tool\test.ps1 -Suite rules    the game rules only (fastest to
#   powershell -File tool\test.ps1 -Suite server   check a rules change)
#   powershell -File tool\test.ps1 -Suite app
#
# The three sets run one after another, and the app's test files one at a time:
# running them side by side made them hang or fail on this PC.
# Set HOCKEY_FLUTTER if Flutter is not in your user folder.
[CmdletBinding()]
param(
    [ValidateSet('all', 'rules', 'server', 'app')]
    [string]$Suite = 'all'
)
# Test names can have characters the console would otherwise garble.
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$root = Split-Path -Parent $PSScriptRoot
$flutterHome = if ($env:HOCKEY_FLUTTER) { $env:HOCKEY_FLUTTER } else { Join-Path $env:USERPROFILE 'flutter' }
$flutter = Join-Path $flutterHome 'bin\flutter.bat'
$dart = Join-Path $flutterHome 'bin\dart.bat'
if (-not (Test-Path $flutter)) { Write-Host "Flutter was not found at $flutterHome"; exit 1 }
$logs = Join-Path $env:TEMP 'hockey-tests'
New-Item -ItemType Directory -Force $logs | Out-Null

$sets = @(
    @{ Name = 'rules'; Folder = Join-Path $root 'packages\hockey_core'; Command = "`"$dart`" test -r compact" },
    @{ Name = 'server'; Folder = Join-Path $root 'server'; Command = "`"$dart`" test -r compact" },
    @{ Name = 'app'; Folder = $root; Command = "`"$flutter`" test --concurrency=1 -r compact" }
) | Where-Object { $Suite -eq 'all' -or $Suite -eq $_.Name }

$failed = @()
foreach ($set in $sets) {
    $log = Join-Path $logs "$($set.Name).log"
    Write-Host "Running the $($set.Name) tests..."
    $started = Get-Date
    Push-Location $set.Folder
    try {
        cmd /c "$($set.Command) > `"$log`" 2>&1"
        $code = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    # The reporter redraws one line, so split on its carriage returns.
    $lines = (Get-Content $log -Raw -Encoding UTF8) -split "`r`n|`n|`r" | Where-Object { $_.Trim() }
    $summary = $lines | Where-Object { $_ -match 'All tests passed|Some tests failed' } | Select-Object -Last 1
    if (-not $summary) { $summary = $lines | Select-Object -Last 1 }
    $took = [int]((Get-Date) - $started).TotalSeconds
    Write-Host "  $(($summary -replace '\s+', ' ').Trim())  (${took}s)"
    if ($code -ne 0) {
        $failed += $set.Name
        $lines | Where-Object { $_ -match '\[E\]|Expected:|Actual:|Error:|EXCEPTION' } |
            Select-Object -Unique -First 30 |
            ForEach-Object { Write-Host "    $(($_ -replace '\s+', ' ').Trim())" }
        Write-Host "  Full output: $log"
    }
}
if ($failed.Count) {
    Write-Host "FAILED: $($failed -join ', ')"
    exit 1
}
Write-Host 'All passed.'
