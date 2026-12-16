# USBDriveTester Quick Start

This guide takes you from the download to a finished test, and then to removing the app. It was written from one walk of `USBDriveTester-1.0-1-6642488.zip` on a Mac mini on macOS 27.0.1. The last section says what that walk did not cover.

The screenshots are all of this app, on the walk's 1 TB test drive. macOS's own dialogs and settings are described, not pictured or quoted, because Apple can change them.

## What you need

- An Apple-silicon Mac. The build's minimum is macOS 26.0.
- An administrator account.
- The USB drive you want to test, **backed up**. The test is non-destructive by design, but a power loss, a cable or enclosure fault, or a drive that fails mid-write can still cost data.
- Time. The walk's 1 TB SSD took 2 h 34 min on a 5 Gb/s link.

## 1. Download and unpack

1. Download `USBDriveTester-1.0-1-6642488.zip` from the [release page](https://github.com/chrisARC3/macos-usbdrivetester/releases).
2. Check it in Terminal. The result should be `713935672b5c4811b9d8fa015bece801270126d36de64d1937e9918c09daf9c6`.

   ```bash
   shasum -a 256 ~/Downloads/USBDriveTester-1.0-1-6642488.zip
   ```

3. Double-click the zip to unpack it.
4. Drag `USBDriveTester` to Applications. **Do not open it yet.** It needs to run from Applications.

## 2. Open it the first time

The app is signed but not notarized, so macOS refuses the first open. If it opens with no refusal, go to section 3.

1. Open `USBDriveTester` from Applications. macOS refuses it. **The highlighted button in that dialog moves the app to the Trash, so do not press it.** Close the dialog with the other button.
2. Open System Settings, go to its privacy and security settings, and find the line that names USBDriveTester. Press the button there that opens the app anyway: *Open Anyway*, as of macOS 27.0.1.
3. macOS asks once more, and again its highlighted button moves the app to the Trash. Press the button that opens the app anyway. macOS may ask you to authenticate.

On the walk, later opens showed no dialog from macOS.

## 3. Install and approve the helper

The app needs its privileged helper to read and write a drive's raw device.

1. Press **Register Helper**.

   ![The app's window saying the privileged helper is not installed yet, with Register Helper and Quit buttons](quick-start-screenshots/register-helper.png)

2. The window changes to say the helper is waiting for your approval. macOS may also post a notification about a background item. Press **Open Login Items…**.

   ![The app's window saying the privileged helper is waiting for your approval, with Open Login Items and Quit buttons](quick-start-screenshots/waiting-for-approval.png)

3. In System Settings, switch USBDriveTester on, and authenticate when asked.
4. Switch back to the app. The window checks again by itself and clears, and the device list shows.

## 4. Choose the drive and start

1. Plug in the drive and select it in the list. Check the serial number in the **Selected device** pane. `disk6` in the picture is only where the drive is right now, and it can name a different drive after a replug.

   ![The main window with a 1 TB drive selected, showing its capacity, serial number and the Start button](quick-start-screenshots/drive-selected.png)

2. Leave **I/O size** at 4 MiB unless you have a reason to change it. **On failure** chooses whether the run logs each failed range and carries on, or stops at the first error. Both are fixed once a run starts.
3. Press **Start**. Read the **Before you start** sheet, check that its question names your drive, and press **Proceed**.

   ![The Before you start sheet, naming the drive by capacity, model and serial, with its warnings and the Cancel and Proceed buttons](quick-start-screenshots/before-you-start.png)

## 5. Grant Full Disk Access

The first Start on a Mac stops here, before anything is written, and the drive stays mounted.

![The app's alert saying Full Disk Access has not been granted, with Open Full Disk Access Settings and Cancel Test buttons](quick-start-screenshots/full-disk-access.png)

> **On macOS 27.3 and later** *(added 2026-12-16; not walked)*: the button opens **Privacy &
> Security** instead of the list, so choose **Full Disk Access** there. To add the app, press **+**,
> choose USBDriveTester, then choose **Bypass System Protections**, not **Choose Folders**, and
> confirm each warning. This app tests the whole drive, not files in folders. Then carry on from
> step 3.

1. Press **Open Full Disk Access Settings…**. System Settings opens at that list.
2. Switch USBDriveTester on. On the walk it was already listed, switched off. If it is not listed, add `/Applications/USBDriveTester.app` with the plus button.
3. Authenticate when asked.
4. macOS may offer to quit and reopen the app. The walk went through both answers, on different grants, and each worked.
5. Back in the app, press **Start** again, then **Proceed**. If the run is refused for Full Disk Access again, quit the app, open it again and retry.

## 6. While it runs

![The main window during a run, showing progress, time remaining, and read, write and R-W-R-C rates](quick-start-screenshots/run-under-way.png)

- The drive's volumes are unmounted for the run and mount again afterwards.
- The app keeps the Mac awake, though the display may sleep.
- **Pause** holds the run. **Stop** ends it, and a stopped run cannot be continued: testing the rest means a new run from the beginning.
- This build's note above the drive list can say devices have connected or disconnected when the only change was the run's own unmount, as it does in the picture.

## 7. Read and export the report

When the run ends, the report opens.

![The run report, headed Completed with no currently-unreadable blocks found, with Export report and Done buttons](quick-start-screenshots/report.png)

**No run history is kept, so exporting is the only way to keep this report.** Press **Export report…**, choose where to save the Markdown file, then press **Done**.

A clean headline reads *Completed — no currently-unreadable blocks were found*. That is a statement about the tested range at that moment. It is not a clean bill of health, because blocks that are degrading but still correctable by the drive's own error correction cannot be seen at the USB block level.

The walk's drive had no failures, so these other headlines come from the app's own text and were not seen on the walk:

| Headline | What it means |
|---|---|
| *Completed with failures — some blocks could not be read, written, or verified* | The whole range was processed. The report lists the blocks that failed. |
| *Stopped on the first error — the rest of the requested range was not tested* | The run used **Stop on first error**. Run again with **Log and continue** to cover the whole range. |
| *Stopped by the user — the rest of the drive was not tested* | Someone pressed **Stop**. Any failures before that are listed. |
| *Incomplete — the run ended before covering the requested range* | The run ended early. |
| *Ended — the drive disappeared from the USB bus, and the rest was not tested* | The drive left the USB bus during the run. |

## 8. Uninstall

Remove the helper first, then the app. Removing the app with its helper still registered was not walked.

1. Stop any run. Uninstalling during a run is refused.
2. Open **Privileged Helper & Diagnostics** with ⇧⌘D and press **Uninstall helper**. It should read *The helper was removed. Status is now notRegistered.*
3. To keep the app, quit it and stop here. Its next open shows the window from section 3 again.
4. To remove the app, quit it and drag `USBDriveTester` from Applications to the Trash.
5. In System Settings' Full Disk Access list, select USBDriveTester and remove it with the minus button. Authenticate if asked.

**What stays behind.** On the walk, USBDriveTester's row stayed in the login items list, and macOS's background-item records still named it, even after these steps. Whether emptying the Trash or restarting clears them was not walked.

## What this guide did not cover

- **A browser download.** The walk's copy arrived by AirDrop.
- **A standard (non-administrator) user.**
- **A report with failing blocks.** The walk's drive had none.
- **A first Full Disk Access grant followed by Start without reopening the app.** That worked on a second grant.
- **Registering the helper again** after uninstalling it.
- **A Mac that had never approved this app.** The walk's Mac had approved an earlier build, though macOS still refused this one.

The [release notes](RELEASE_NOTES.md) cover what else this build does and what its log records.
