# Run by the "Arrival - Update Gaming Youtube Data" scheduled task.
# Rescans the clip folders, and commits + pushes the page only if the numbers changed.
# Log: %LOCALAPPDATA%\ArrivalGH\gaming-youtube-data.log

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$page = 'gaming-youtube-data.html'
$logDir = Join-Path $env:LOCALAPPDATA 'ArrivalGH'
$log = Join-Path $logDir 'gaming-youtube-data.log'
New-Item -ItemType Directory -Force $logDir | Out-Null

function Write-Log([string]$msg) {
    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $msg" | Out-File -FilePath $log -Append -Encoding utf8
}

# git writes progress to stderr; keep that from counting as a PowerShell error
function Invoke-Git {
    $ErrorActionPreference = 'Continue'
    $out = & git -C $repo @args 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') failed: $($out -join ' ')" }
    return $out
}

try {
    if (-not (Test-Path -LiteralPath 'W:\YouTube Gaming Clips')) {
        Write-Log 'Skipped: W: drive not connected.'
        exit 0
    }

    $summary = & (Join-Path $PSScriptRoot 'update-gaming-youtube-data.ps1') 6>&1 | Select-Object -Last 1

    # Ignore a change to the "Last updated" time alone
    & git -C $repo diff --quiet -I 'Last updated: ' -- $page
    if ($LASTEXITCODE -eq 0) {
        Invoke-Git checkout -- $page | Out-Null
        Write-Log "No change. ($summary)"
        exit 0
    }

    Invoke-Git commit -q -m "update Gaming Youtube Data (scheduled)" -- $page | Out-Null
    try {
        Invoke-Git push -q origin main | Out-Null
    } catch {
        # someone pushed from elsewhere: catch up, then push again
        Invoke-Git pull -q --rebase --autostash origin main | Out-Null
        Invoke-Git push -q origin main | Out-Null
    }
    Write-Log "Updated and pushed. ($summary)"
}
catch {
    Write-Log "FAILED: $_"
    exit 1
}
