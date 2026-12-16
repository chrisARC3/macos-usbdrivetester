# USBDriveTester 1.0.1 — release notes

## Why 1.0.1 exists

**Release 1.0 now draws a malware warning, and 1.0.1 replaces it.** The certificate 1.0 was signed
with has been revoked, so macOS treats a downloaded 1.0 as malware and will not open it. 1.0.1 is
signed with a new certificate under the same Team ID, `5JC55GTLZA`, issued 2026-12-15.

What else changed since 1.0:

- **Full Disk Access on macOS 27.3.** 27.3 changed how the permission is granted, and the app's
  *Open Full Disk Access Settings…* button now lands on Privacy & Security instead of the Full Disk
  Access list. The dialog now says what to do from there, including the step 27.3 makes easy to get
  wrong: choose **Bypass System Protections**, not **Choose Folders**. This app tests the whole
  drive, not files in folders.
- The two fixes 1.0 listed as *in the source but not in this build* are in 1.0.1 (below).
- Built with Xcode 27.3 against the macOS 27.3 SDK.


USBDriveTester tests a whole USB drive. It reads every block, writes the same bytes back, reads them again and compares, with caching bypassed. That refreshes charge retention and finds hard faults. It needs a privileged helper, because only the helper can open a drive's raw device.

**Back up the drive first.** The test is non-destructive by design, but a power loss, a cable or enclosure fault, or a drive that fails mid-write can still cost data.

- A full pass rewrites every block, which spends flash write endurance. On SSDs and USB flash media, run it occasionally, not on a schedule.
- A clean result is not a clean bill of health. Blocks that are degrading but still correctable by the drive's own error correction cannot be seen at the USB block level.
- This software is not claimed to be production ready.

## Download

| | |
|---|---|
| File | `USBDriveTester-1.0.1-2-7dcb356.zip` |
| SHA-256 | `057c93170a1936f28cab36097df0a77f9ea94a765134ee791058037cd84401db` |
| Version | 1.0.1 (2) |
| Built from | commit `7dcb356` |
| Needs | An Apple-silicon Mac and an administrator account |
| macOS | The build's minimum is 26.0. It was built and tested on 27.3. The walk behind the guide ran on 27.0.1, with release 1.0. |

To check the download:

```bash
shasum -a 256 ~/Downloads/USBDriveTester-1.0.1-2-7dcb356.zip
```

The steps from download to uninstall are in the [Quick Start Guide](https://github.com/chrisARC3/macos-usbdrivetester/blob/main/Quick_Start_Guide.md).

## It is signed, but not notarized

The app and its helper are signed with an Apple Development certificate under Team ID `5JC55GTLZA`, with the hardened runtime on. They are not notarized, because that needs a paid Apple Developer Program membership this project does not have. So macOS refuses the first open, and you have to approve the app yourself:

1. Open the app from Applications. macOS refuses it. **The highlighted button in that dialog moves the app to the Trash, so do not press it.** Close the dialog with the other button.
2. Open System Settings, go to its privacy and security settings, and find the line that names USBDriveTester. Press the button there that opens the app anyway: *Open Anyway*, as of macOS 27.0.1.
3. macOS asks once more, and again its highlighted button moves the app to the Trash. Press the button that opens the app anyway. macOS may ask you to authenticate.

The app has no entitlements. The helper has one, `com.apple.application-identifier`, which Xcode adds by itself when it signs a command-line tool that has no entitlements file and no provisioning profile. The project does not request it, and the helper ran with it on the walk's Mac.

The signing certificate expires on 2027-12-15. The build carries a secure timestamp, but whether it still launches, and whether the helper still accepts it, after that date is not known and cannot be measured before then.

## What the log names

The app and the helper write drives' serial numbers, model names and volume names to the macOS unified log, **unredacted**. They appear in `log show`, in Console and in anything that exports the log.

## What a drive's serial number identifies

The app and the report identify a drive by its USB serial number, because a name like `disk6` can mean a different drive after a replug. That serial identifies the USB device presented to the Mac, which is not always the drive:

- **In a bare enclosure, the serial belongs to the enclosure's bridge.** Swapping the drive inside leaves the reported serial unchanged, so two SSDs tested in the same caddy are reported under one identity. Nothing visible at the USB block level can see past the bridge.
- **Some bridges report a placeholder.** The app rejects any serial that is a single repeated character and reports *no serial* instead. Such a drive is labelled that way, and its report says its results cannot be told apart from an identical model's.

## How much of a run is the Mac, not the drive

Measured on this build, in one session on a 1 TB portable SSD reading at about 470 MB/s: host work took **3.1%** of device I/O time, and the helper used **5.4% of one CPU core**, peaking at 10.2%. Those figures cover all four I/O sizes together. At that speed the drive sets the pace.

Host cost follows the bytes moved, not the number of chunks, so a larger I/O size does not reduce it. (That relationship was measured on an earlier, instrumented build.) Its share of run time rises with transport speed, so **on the fastest transports a meaningful fraction of run time is host processing, not device I/O**.

Scaled in proportion from the figures above, and **not measured**:

| Transport | Share of run time | Helper CPU |
|---|---|---|
| About 2 GB/s (USB 3.2 Gen 2×2) | about 13% | about 23% of one core |
| About 3.8 GB/s (USB4 or Thunderbolt) | about 25% | about 44% of one core |

A run stays limited by the drive on every transport this tool is likely to meet.

## Fixed since 1.0

- During a run, the main window's note could say devices had connected or disconnected when the only change was the run's own unmount.
- The `run report exported` log line called its count `bytes`, and it counted characters. The report itself was unaffected.

## What this build still does

Not fixed in any build:

- Whenever the helper is not answering, the app tries to connect to it about once a second, and the attempts show up in the system log. That includes the time it waits at its helper window and the time after you uninstall the helper. If you are not about to approve the helper, quit the app rather than leaving it open.
- The helper window names macOS's places as they are on macOS 27.0.1, such as *Allow in the Background*. If a later macOS renames them, the text will point at something that is no longer there. What you are looking for is USBDriveTester's switch.

## What was and was not checked

**On 1.0.1**, all on 2026-12-16 with Xcode 27.3 on macOS 27.3: the automated suite, 1352 tests, passed on the source this build was made from. The release script's checks passed on the artefact: both binaries signed under Team ID `5JC55GTLZA` with a secure timestamp, the hardened runtime on, the helper's signing requirement satisfied by both and refused to a wrong Team ID, no coverage counters or build-machine paths, Apple silicon only, minimum macOS 26.0. Gatekeeper's assessment (`spctl`) rejects it, as expected for an app that is not notarized. A development build made from the same day's source, before the Full Disk Access text changed, completed one full run on a small USB thumb drive on macOS 27.3. It was also opened and used on a second Mac, an M1 Mac mini, by its developer; which copy, and whether it arrived as a download, is not recorded.

**Not run on 1.0.1:** the four hardware test scripts, the longer checklists, and granting Full Disk Access for the first time on macOS 27.3. The Full Disk Access steps above follow how 27.3 is documented to work. They have not been walked.

**On release 1.0**, the whole path was walked once on a Mac mini on macOS 27.0.1: a copy that arrived by AirDrop, the first open, the helper's approval, Full Disk Access, a full run on a 1 TB portable SSD, the report's export, the uninstall and the app's removal. That Mac had approved an earlier build of this app. The four hardware test scripts also passed on it on a development Mac.

Not walked on this build:

- **A browser download**, which is how this page delivers it. Only AirDrop was walked.
- A standard (non-administrator) user.
- A report with failing blocks. The test drive had none.
- Granting Full Disk Access for the first time and pressing Start without reopening the app. It worked on a second grant.
- Registering the helper again after uninstalling it.
- The longer checklists for run control, device loss and sleep prevention. They were last walked on earlier builds.
