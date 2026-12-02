# Remove-StaleProfiles

A PowerShell script that finds and removes Windows user profiles that haven't been used in a set number of days, with a dry-run mode, protected accounts, and a timestamped log.

## Background

While supporting a fleet of student laptops at a school, I kept running into a recurring problem: user profiles, including roaming profiles, piled up on shared machines and caused slow performance and repeat support issues. I wrote a script to clean up old profiles automatically. This repository is a clean rebuild of that idea from scratch, written generically and without any employer code or environment details, with added safety features.

## What it does

1. Enumerates user profiles on the local computer (`Win32_UserProfile`).
2. Skips system profiles, profiles currently loaded (signed-in users), and any account on an exclusion list.
3. Determines each profile's last activity from the `NTUSER.DAT` last-write time, falling back to `LastUseTime` if that file is missing.
4. Deletes profiles inactive longer than the threshold (default 14 days), removing both the folder and the registry entry.
5. Logs every decision (kept, skipped, deleted, failed) with a timestamp.

## Features

- **Dry run:** `-WhatIf` shows what would be deleted without deleting anything, and still writes the log.
- **Protected accounts:** system, loaded, and excluded profiles are never touched.
- **Configurable:** age threshold, excluded users, roaming-only filter, and log path are all parameters.
- **Error handling:** a failure on one profile is logged and does not stop the run.
- **Built-in help:** `Get-Help .\Remove-StaleProfiles.ps1 -Full`

## Usage

Run from an elevated PowerShell session.

```powershell
# Preview only
.\Remove-StaleProfiles.ps1 -WhatIf -Verbose

# Delete profiles inactive for more than 30 days, never touching listed accounts
.\Remove-StaleProfiles.ps1 -DaysInactive 30 -ExcludeUsers 'Administrator','svc_backup'

# Only consider roaming profiles
.\Remove-StaleProfiles.ps1 -RoamingOnly
```

| Parameter | Default | Description |
|---|---|---|
| `-DaysInactive` | 14 | Profiles unused longer than this are deleted |
| `-ExcludeUsers` | Administrator, Public, Default | Profile folder names that are never deleted |
| `-RoamingOnly` | off | Only consider roaming-configured profiles |
| `-LogPath` | `C:\ProgramData\ProfileCleanup\cleanup.log` | Where the log is written |

## Example output

Dry run with one aged test profile (`TestUser1`) and one recent profile (`TestUser2`):

```
[INFO] Starting cleanup on POTATOCAKE. Threshold: 14 days (cutoff 11/18/2026 10:57:20).
[INFO] Kept TestUser2 (last used 12/02/2026 10:53:58).
[INFO] WhatIf: would delete TestUser1 (last used 11/12/2026 10:54:28).
[INFO] Cleanup finished.
```

Real run:

```
[INFO] Kept TestUser2 (last used 12/02/2026 10:53:58).
[INFO] Deleted TestUser1 (last used 11/12/2026 10:54:28).
[INFO] Cleanup finished.
```

## Testing

Tested on a Windows machine using local test accounts:

1. Created two local users and signed in as each to generate profiles.
2. Set one profile's `NTUSER.DAT` last-write time to 20 days ago.
3. Ran a dry run and confirmed only the aged profile was flagged.
4. Ran the script for real and confirmed the aged profile's folder and registry entry were removed, while the recent profile and the signed-in user's profile were untouched.

*(Add screenshots to a `docs/` folder and link them here.)*

## Design notes

- **Why NTUSER.DAT?** On newer Windows 10/11 builds, the `LastUseTime` property can be reset by system activity, so it can make an old profile look recent. The registry hive file's last-write time is a more dependable signal of when a user last signed in.
- **Why `Remove-CimInstance`?** Deleting the folder by hand leaves the profile's registry entry behind, which can cause problems the next time that user signs in. Removing the `Win32_UserProfile` instance cleans up both.
- **Why skip loaded profiles?** Deleting the profile of a user who is signed in would be destructive, and the script is meant to be safe to run unattended.

## Running automatically (optional)

The original use case ran this at user logon. One approach is a scheduled task with an "At log on" trigger, running as SYSTEM with highest privileges, using these action arguments:

```
powershell.exe -ExecutionPolicy Bypass -File "C:\Path\Remove-StaleProfiles.ps1"
```

*(I have not tested scheduled-task deployment in this repository, so verify it in your own environment before relying on it.)*

## Troubleshooting

- **"Running scripts is disabled on this system":** the execution policy is blocking the script. For a single session, run `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`.
- **No profiles found:** profiles for signed-in users and system accounts are skipped by design. A local account only has a profile after its first sign-in.
- **"FAILED to delete" in the log:** the profile is likely locked. Reboot and try again.

## Limitations and next steps

- Runs against the local computer only; remote or fleet-wide execution would need PowerShell remoting or a management tool.
- Logging is plain text; structured (CSV/JSON) logging would make reporting easier.
- Pester tests would formalize the manual test steps above.

## Disclaimer

This script permanently deletes user data. Always run with `-WhatIf` first and test on a non-production machine.

## License

MIT
