# Test evidence

These are the logs, gate captures and screenshots behind the project's recorded passes. They stay on the development Mac and are not published: everything in this folder except this README is git-ignored, so a clone of the repository holds only this file.

They are private because the logs name drive serials, volume names, the host and other apps, the BTM dumps list every login item on the Mac, and some screenshots show the account's name and picture. One log is also too big for GitHub, at 183 MB against its 100 MB limit.

## What is here

| Path | What it holds |
|---|---|
| `step-15/` | Step 15's walk: live log streams per launch, gate output, walk notes and reports |
| `step-16/` | Step 16's gate output, installs, BTM dumps, the release read-back and the build installed before them |
| `step-16/clean-mac-walk-a7eee6c-2026-10-12/` | The first walk on the clean Mac mini, of build `a7eee6c` |
| `step-16/clean-mac-rewalk-6642488-2026-10-13-to-31/` | The whole re-walk on that Mac, of the release build, `6642488` |
| `step-16/clean-mac-rewalk-partial-copy-2026-10-14/` | A copy of the re-walk's folder taken part-way through. Its `log-stream.txt` is the only copy of the lines it covers, so it is kept beside the whole one, not merged into it |
| `incident-2026-10-03-repo-drive-0-bytes/` | The kernel panic of 2026-10-02 and the drive that then read 0 bytes. Start at its `README.txt` |
| `tmp-archive-2026-09-30/` | Claude Code's temporary files for this repository, saved before a restart. Start at its `README.txt` |
| `tmp-archive-2026-11-02/` | The same again, saved when the repository was tidied |
| `moved-2026-11-02-sha256.txt` | The checksum, size and path of every file the move below covered |

Save new evidence under its step's folder, with the date in the file name.

## Where the old paths went

The evidence moved here on 2026-11-02. Documents written before then name the old paths, and stay as written.

| Old path | Now, under `evidence/` |
|---|---|
| `USBDriveTester-evidence/step-15/` | `step-15/` |
| `USBDriveTester-evidence/step-16/` | `step-16/` |
| `USBDriveTester-evidence/step-16/USBDriveTester-clean-mac/` | `step-16/clean-mac-walk-a7eee6c-2026-10-12/` |
| `USBDriveTester-evidence/2026-10-03-repo-drive-0-bytes/` | `incident-2026-10-03-repo-drive-0-bytes/` |
| `USBDriveTester-rewalk/` at the repository's root | `step-16/clean-mac-rewalk-6642488-2026-10-13-to-31/` |
| `USBDriveTester-rewalk/` beside the repository | `step-16/clean-mac-rewalk-partial-copy-2026-10-14/` |
| `USBDriveTester-tmp-archive-2026-09-30/` beside the repository | `tmp-archive-2026-09-30/` |

`/Users/Shared/USBDriveTester-rewalk/`, in Step 16's checklist, is the folder on the Mac mini. It did not move.

## What was checked

On 2026-11-02, all 937 files, `.DS_Store` aside, matched before and after the move by sha256, size and modification time. The comparison covers those files on that day, and says nothing of a later change to them.
