# Puts the current code on the live game, the same careful way every time:
#   1. checks that no game is being played, and that there is an update notice
#   2. builds the web app into a spare folder, while the game keeps running
#   3. stops only the game server (never the tunnels)
#   4. backs up the game data and checks that the copy matches
#   5. swaps in the new web app, keeping the old one, and restarts the server
#   6. checks that the game answers, and shows where it is
#
#   powershell -File tool\deploy.ps1 -CheckOnly           look, change nothing
#   powershell -File tool\deploy.ps1 -Name update-36      deploy (asks first)
#   powershell -File tool\deploy.ps1 -ResetLeague         deploy and start the
#       league over, keeping the accounts. Erases the league for everyone.
#   powershell -File tool\deploy.ps1 -RemoveAccounts <name>,<name>
#   powershell -File tool\deploy.ps1 -RemoveAccountsContaining <text> -ExpectAccounts <n>
#       deploy and remove those accounts for good. The computer runs their
#       clubs from then on (server\bin\remove_account.dart).
#
# Run the tests first (tool\test.ps1). See docs\running-the-game.md.
[CmdletBinding()]
param(
    # Names the backup folder: server\data-backup-before-<Name>.
    [string]$Name = (Get-Date -Format 'yyyy-MM-dd-HHmm'),
    [int]$Port = 8080,
    # These two and -Port are only for trying this script on a spare copy of
    # the game, and have to be changed together. The live game uses the defaults.
    [string]$DataDir,
    [string]$WebDir,
    # Only when the app itself has not changed.
    [switch]$SkipBuild,
    # Only for changes that players cannot see. Others need a notice.
    [switch]$SkipNoticeCheck,
    # Restart even though a game may be on. It is then played again.
    [switch]$Force,
    # After the backup, erase the league (accounts are kept) before restarting.
    [switch]$ResetLeague,
    # After the backup, remove these accounts for good. The computer runs their
    # clubs from then on.
    [string[]]$RemoveAccounts,
    # Or every account whose name contains this, if there are -ExpectAccounts.
    [string]$RemoveAccountsContaining,
    [int]$ExpectAccounts = -1,
    [switch]$CheckOnly,
    # Do not ask before restarting.
    [switch]$Yes
)
$ErrorActionPreference = 'Stop'
if ($Name -notmatch '^[A-Za-z0-9._-]+$') { Write-Host 'Use letters, digits, dots and dashes in -Name.'; exit 1 }
$root = Split-Path -Parent $PSScriptRoot
$server = Join-Path $root 'server'
$defaultData = Join-Path $server 'data'
$defaultWeb = Join-Path $root 'build\web'
if (-not $DataDir) { $DataDir = $defaultData }
if (-not $WebDir) { $WebDir = $defaultWeb }
# Full paths, because the server is started from another folder.
$DataDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DataDir).TrimEnd('\')
$WebDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($WebDir).TrimEnd('\')
# A spare copy must share nothing with the live game, or trying the script out
# would stop the live server or replace what players are using.
$live = $Port -eq 8080 -and $DataDir -eq $defaultData -and $WebDir -eq $defaultWeb
$spare = $Port -ne 8080 -and $DataDir -ne $defaultData -and $WebDir -ne $defaultWeb
if (-not ($live -or $spare)) {
    Write-Host 'STOPPED: change -Port, -DataDir and -WebDir together (a spare copy), or none of them (the live game).' -ForegroundColor Red
    exit 1
}
$flutterHome = if ($env:HOCKEY_FLUTTER) { $env:HOCKEY_FLUTTER } else { Join-Path $env:USERPROFILE 'flutter' }
$flutter = Join-Path $flutterHome 'bin\flutter.bat'
$dart = Join-Path $flutterHome 'bin\cache\dart-sdk\bin\dart.exe'
if (-not (Test-Path $flutter) -or -not (Test-Path $dart)) { Write-Host "Flutter was not found at $flutterHome"; exit 1 }
$backup = "$DataDir-backup-before-$Name"
$hasGame = Test-Path (Join-Path $DataDir 'hockey.db')
$removing = @()
if ($RemoveAccounts) { $removing = @($RemoveAccounts) }
if ($RemoveAccountsContaining) {
    if ($removing.Count -or $ExpectAccounts -lt 1) { Write-Host 'Use -RemoveAccounts, or -RemoveAccountsContaining with -ExpectAccounts.'; exit 1 }
    $removing = @('--containing', $RemoveAccountsContaining, '--expect', "$ExpectAccounts")
}
if ($removing.Count -and $ResetLeague) { Write-Host 'Remove accounts or reset the league, not both at once.'; exit 1 }

function Stop-With([string]$why) {
    Write-Host "STOPPED: $why" -ForegroundColor Red
    exit 1
}

# The game server for this port only: dart.exe and the dartvm.exe it starts.
function Get-GameProcess {
    @(Get-CimInstance Win32_Process | Where-Object {
            $_.Name -match '^(dart|dartvm)\.exe$' -and
            $_.CommandLine -match 'bin[\\/]server\.dart' -and
            $_.CommandLine -match "--port\s+$Port(\s|$)"
        })
}

function Get-Listener {
    (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
            Select-Object -First 1).OwningProcess
}

function Get-GameStatus {
    Push-Location $server
    try { $output = & $dart run bin/status.dart --data $DataDir --json }
    finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { Stop-With 'could not read the state of the game.' }
    if (($output -join "`n") -notmatch '(\{"savedEngine".*\})') { Stop-With "unexpected status output: $output" }
    $Matches[1] | ConvertFrom-Json
}

# A game takes only a few minutes, so wait for one to finish rather than give
# up, looking often enough to catch a short break between games.
function Wait-ForSafeRestart($status) {
    # A league about to be erased has no game worth waiting for.
    if ($Force -or $ResetLeague) { return }
    $until = (Get-Date).AddMinutes(30)
    if (-not $status.safeToRestart) {
        Write-Host 'A game may be on. Waiting for it to finish...'
    }
    while (-not $status.safeToRestart) {
        if ((Get-Date) -ge $until) {
            Stop-With 'games were still being played after 30 minutes. Try again later (or pass -Force). Nothing was changed.'
        }
        Start-Sleep -Seconds 15
        $status = Get-GameStatus
    }
}

function Start-Game {
    $arguments = @('run', 'bin/server.dart', '--host', '127.0.0.1', '--port', "$Port", '--behind-cloudflare')
    # Start-Process joins these with spaces, so paths need their own quotes.
    if ($DataDir -ne $defaultData) { $arguments += @('--data', "`"$DataDir`"") }
    if ($WebDir -ne $defaultWeb) { $arguments += @('--web', "`"$WebDir`"") }
    New-Item -ItemType Directory -Force $DataDir | Out-Null
    Start-Process -FilePath $dart -ArgumentList $arguments -WorkingDirectory $server -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $DataDir 'startup.log') `
        -RedirectStandardError (Join-Path $DataDir 'startup.err.log')
    $deadline = (Get-Date).AddSeconds(120)
    while ((Get-Date) -lt $deadline -and -not (Get-Listener)) { Start-Sleep -Seconds 1 }
    return [bool](Get-Listener)
}

# ---- 1. checks, which change nothing
if ($hasGame) {
    $status = Get-GameStatus
    Write-Host "The game: season $($status.season), $($status.phase); $($status.managers) managers; safe to restart: $($status.safeToRestart)"
    Write-Host "Rules version saved $($status.savedEngine), code $($status.codeEngine). Notices sent up to $($status.noticesSent), code has up to $($status.newestNotice)."
} else {
    Write-Host "There is no game in $DataDir yet: starting the server will create one."
}
# Always wrapped in @(): this PowerShell cannot count a single process otherwise.
$running = @(Get-GameProcess)
Write-Host "Server processes on port ${Port}: $(if ($running.Count) { ($running.ProcessId -join ', ') } else { 'none' })"
if ($CheckOnly) { Write-Host 'Check only: nothing was changed.'; exit 0 }

if ($hasGame) {
    # With no server running there is no game to interrupt.
    if ($running.Count) { Wait-ForSafeRestart $status }
    if (-not $SkipNoticeCheck -and $status.newestNotice -le $status.noticesSent) {
        Stop-With 'there is no new update notice. Add one to packages\hockey_core\lib\src\updates.dart (every change players can see needs one), or pass -SkipNoticeCheck.'
    }
}
if (Test-Path $backup) { Stop-With "the backup folder $backup already exists. Choose another -Name." }
if (-not $Yes) {
    $erase = if ($ResetLeague) { ' THIS ERASES THE LEAGUE (accounts are kept).' }
    elseif ($removing.Count) { ' THIS REMOVES ACCOUNTS for good; the computer runs their clubs.' } else { '' }
    $answer = Read-Host "Restart the game on port $Port?$erase It is offline for a short while. Type yes to go on"
    if ($answer -ne 'yes') { Stop-With 'not confirmed. Nothing was changed.' }
}

# ---- 2. build, while the game keeps running
$next = "$WebDir-next"
if (-not $SkipBuild) {
    Write-Host 'Building the web app (the game keeps running meanwhile)...'
    if (Test-Path $next) { Remove-Item -Recurse -Force $next }
    Push-Location $root
    try { & $flutter build web --release --no-web-resources-cdn --output $next }
    finally { Pop-Location }
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $next 'main.dart.js'))) {
        Stop-With 'the web build failed. The game was not touched.'
    }
    # Someone may have started a game while it was building.
    if ($hasGame -and @(Get-GameProcess).Count) { Wait-ForSafeRestart (Get-GameStatus) }
}

# ---- 3. stop only the game server
$running = @(Get-GameProcess)
$listener = Get-Listener
if ($listener -and ($running.ProcessId -notcontains $listener)) {
    Stop-With "port $Port is used by something that is not this game server (process $listener). Nothing was stopped."
}
if ($running.Count) {
    Write-Host "Stopping the game server ($($running.ProcessId -join ', '))..."
    $running | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Wait-Process -Id $running.ProcessId -Timeout 30 -ErrorAction SilentlyContinue
    if (Get-Listener) { Stop-With "port $Port is still in use after stopping the server." }
}

# ---- 4 and 5. back up, swap the web app, restart. From here, whatever fails,
# the server is started again so that the game is not left down.
$problem = $null
try {
    if (Test-Path $DataDir) {
        Copy-Item -Path $DataDir -Destination $backup -Recurse
        $different = @(Get-ChildItem $DataDir -File |
                Where-Object { $_.Name -notlike 'cloudflared*' } |
                Where-Object {
                    $copy = Join-Path $backup $_.Name
                    -not (Test-Path $copy) -or (Get-FileHash $_.FullName).Hash -ne (Get-FileHash $copy).Hash
                })
        if ($different.Count) { throw "the backup does not match: $($different.Name -join ', ')" }
        Write-Host "Backed up to $backup"
    }
    if (-not $SkipBuild) {
        $previous = "$WebDir-previous"
        if (Test-Path $previous) { Remove-Item -Recurse -Force $previous }
        $hadWeb = Test-Path $WebDir
        if ($hadWeb) { Rename-Item $WebDir (Split-Path -Leaf $previous) }
        Rename-Item $next (Split-Path -Leaf $WebDir)
        Write-Host "New web app in place.$(if ($hadWeb) { " The old one is in $previous" })"
    }
    # Last, and only once the backup above has been checked.
    if ($ResetLeague) {
        Push-Location $server
        try { $said = & $dart run bin/reset_league.dart --yes --data $DataDir }
        finally { Pop-Location }
        if ($LASTEXITCODE -ne 0) { throw "the league was not reset: $said" }
        Write-Host ($said | Select-Object -Last 1)
    }
    if ($removing.Count) {
        Push-Location $server
        try { $said = & $dart run bin/remove_account.dart --yes --data $DataDir @removing }
        finally { Pop-Location }
        if ($LASTEXITCODE -ne 0) { throw 'no account was removed (the reason is just above).' }
        Write-Host ($said | Select-Object -Last 1)
    }
} catch {
    $problem = $_
    Write-Host "Something went wrong: $problem" -ForegroundColor Red
    Write-Host 'Starting the server again anyway, so the game is not left down.'
}

Write-Host 'Starting the game server...'
if (-not (Start-Game)) {
    Get-Content (Join-Path $DataDir 'startup.err.log') -ErrorAction SilentlyContinue | Select-Object -Last 20
    Stop-With "the server did not start. Its log is in $DataDir\startup.err.log; the backup is $backup."
}
if ($problem) { Stop-With "the server is running again, but the deploy did not finish: $problem" }

# ---- 6. check
$answered = $false
try { $answered = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 "http://127.0.0.1:$Port/").StatusCode -eq 200 }
catch { Write-Host "The page check failed: $_" }
if (-not $answered) { Stop-With 'the server started but its page did not answer. Check startup.err.log.' }
Get-Content (Join-Path $DataDir 'startup.log') | Select-Object -Last 4
$after = Get-GameStatus
Write-Host "Now: season $($after.season), $($after.phase); rules version $($after.savedEngine); notices sent up to $($after.noticesSent); managers $($after.managers); stored results $($after.results)."
Write-Host "Done. The game answers on port $Port.$(if ($live) { ' Check the public address too.' })" -ForegroundColor Green
