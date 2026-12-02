<#
.SYNOPSIS
Removes user profiles that have not been used in a set number of days.

.DESCRIPTION
Scans the local computer for user profiles, skips system, loaded (logged-in),
and excluded accounts, and deletes profiles that have been inactive longer
than the threshold. Supports -WhatIf for a safe dry run, and writes a
timestamped log of every decision.

.PARAMETER DaysInactive
Profiles unused for more than this many days are deleted. Default: 14.

.PARAMETER ExcludeUsers
Profile folder names that must never be deleted.

.PARAMETER RoamingOnly
Only consider profiles configured as roaming profiles.

.PARAMETER LogPath
Where to write the log file.

.EXAMPLE
.\Remove-StaleProfiles.ps1 -WhatIf
Shows which profiles would be deleted without deleting anything.

.EXAMPLE
.\Remove-StaleProfiles.ps1 -DaysInactive 30 -ExcludeUsers 'Administrator','svc_backup'
Deletes profiles inactive for more than 30 days, never touching the listed accounts.

.NOTES
Run from an elevated session or as SYSTEM (for example, a scheduled task).
Always test on a VM with disposable accounts first.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [int]$DaysInactive = 14,
    [string[]]$ExcludeUsers = @('Administrator', 'Public', 'Default'),
    [switch]$RoamingOnly,
    [string]$LogPath = "$env:ProgramData\ProfileCleanup\cleanup.log"
)

function Write-Log {
    param([string]$Message, [string]$Level = 'INFO')
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    try {
        $dir = Split-Path $LogPath -Parent
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Add-Content -Path $LogPath -Value $line
    }
    catch {
        Write-Warning "Could not write to log: $_"
    }
    Write-Verbose $line
}

$cutoff = (Get-Date).AddDays(-$DaysInactive)
Write-Log "Starting cleanup on $env:COMPUTERNAME. Threshold: $DaysInactive days (cutoff $cutoff)."

# Skip built-in/system profiles and any profile currently loaded (user logged in).
$profiles = Get-CimInstance -ClassName Win32_UserProfile |
    Where-Object { -not $_.Special -and -not $_.Loaded }

if ($RoamingOnly) {
    $profiles = $profiles | Where-Object { $_.RoamingConfigured }
}

foreach ($profile in $profiles) {
    $name = Split-Path $profile.LocalPath -Leaf

    if ($ExcludeUsers -contains $name) {
        Write-Log "Skipped $name (excluded account)."
        continue
    }

    # LastUseTime can be unreliable on newer Windows 10/11 builds, so prefer
    # the last write time of the profile's NTUSER.DAT file when it exists.
    $ntuser = Join-Path $profile.LocalPath 'NTUSER.DAT'
    $item = Get-Item -LiteralPath $ntuser -Force -ErrorAction SilentlyContinue
    $lastUse = if ($item) { $item.LastWriteTime } else { $profile.LastUseTime }

    if (-not $lastUse) {
        Write-Log "Skipped $name (no last-use information available)." 'WARN'
        continue
    }

    if ($lastUse -ge $cutoff) {
        Write-Log "Kept $name (last used $lastUse)."
        continue
    }

    if ($PSCmdlet.ShouldProcess($profile.LocalPath, "Delete profile inactive since $lastUse")) {
        try {
            Remove-CimInstance -InputObject $profile -ErrorAction Stop
            Write-Log "Deleted $name (last used $lastUse)."
        }
        catch {
            Write-Log "FAILED to delete $name : $($_.Exception.Message)" 'ERROR'
        }
    }
    else {
        Write-Log "WhatIf: would delete $name (last used $lastUse)."
    }
}

Write-Log 'Cleanup finished.'