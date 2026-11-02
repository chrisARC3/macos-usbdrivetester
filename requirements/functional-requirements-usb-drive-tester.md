# Functional Requirements: USB Drive Retention & Hard-Fault Tester

**Status:** Baselined (amended — see [Amendments](#amendments-to-the-baseline))
**Date:** 2026-06-25
**Baselined:** 2026-06-25
**Last amended:** 2026-08-05 (FR-SAFE-5 withdrawn, FR-SAFE-6 reversed, FR-SAFE-7 moot — the run owns unmount and acquire)
**Last recorded (no change):** 2026-08-06 (when a BSD name may be used; FR-DEV-3 confirmed under challenge)
**Source documents:** [product-brief-usb-drive-tester.md](product-brief-usb-drive-tester.md), [ADR-001-usb-drive-tester.md](ADR-001-usb-drive-tester.md)
**Companion document:** [Non-Functional Requirements](nonfunctional-requirements-usb-drive-tester.md) (Baselined 2026-06-25)

## Purpose & Scope

This document specifies the **functional requirements** — the observable behaviors and capabilities the system must provide. Quality attributes (performance targets, security hardening, reliability, usability standards, platform/compatibility constraints, maintainability) are deliberately excluded and will be captured in the companion non-functional requirements document.

## Conventions

- Each requirement has a unique ID of the form `FR-<AREA>-<n>`.
- "**shall**" denotes a mandatory requirement; "**should**" a recommended one.
- **Priority** uses MoSCoW: **M** (Must have for first release), **S** (Should have), **C** (Could have / later).
- **Source** cites the originating statement in the product brief (PB) or ADR.

## Functional Areas

| Area code | Description |
|-----------|-------------|
| ARCH | Application architecture & privilege model |
| DEV  | Device discovery & selection |
| SAFE | Pre-test safety guards |
| TEST | Test execution core (read → write-back → verify) |
| FAIL | I/O failure handling |
| CTRL | Run control state machine |
| METR | Metrics capture & live monitoring |
| RPT  | End-of-run reporting |
| WARN | User warnings & honest framing |

---

## FR-ARCH — Application Architecture & Privilege Model

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-ARCH-1 | The system shall be delivered as two executables: an unprivileged GUI application and a privileged helper that performs raw block-level I/O. | M | PB Software Architecture; ADR Decision |
| FR-ARCH-2 | The GUI application shall provide all device-control and monitoring functions and shall never itself run with elevated privileges. | M | ADR Decision; ADR Pros |
| FR-ARCH-3 | The privileged helper shall be registered/installed as a LaunchDaemon via `SMAppService`. | M | ADR Decision; Action Item 2 |
| FR-ARCH-4 | The GUI and helper shall communicate over an authenticated XPC connection. | M | ADR Decision |
| FR-ARCH-5 | The helper shall validate the calling client's code signature before accepting privileged commands. | M | ADR Cons; Action Item 2 |
| FR-ARCH-6 | The system shall perform all raw, uncached, block-level read and write operations exclusively within the privileged helper. | M | ADR Decision |

## FR-DEV — Device Discovery & Selection

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-DEV-1 | On launch, the system shall enumerate all connected USB mass-storage devices and display them in a list view. | M | PB Upon launch; Action Item 3 |
| FR-DEV-2 | The device list shall be presented in a stable order (sorted by BSD device name). | M | ADR Action Item 3 |
| FR-DEV-3 | The system shall select the first discovered device as the default selection in the list. | M | PB Upon launch; **confirmed under challenge 2026-08-06** — see Amendments before proposing a "smarter" default |
| FR-DEV-4 | The user shall be able to change the selected device from the list before starting a test. | M | PB Upon launch (implied) |
| FR-DEV-5 | For the selected device, the system shall determine and use the device's logical block size and total block count. | M | ADR Action Item 5 |
| FR-DEV-6 | The system should display identifying information for each listed device sufficient for the user to distinguish devices (e.g., BSD name, capacity, model/identifier). | S | PB Upon launch (implied) |
| FR-DEV-7 | The system should reflect device connect/disconnect changes in the list while no test is running. | S | PB Upon launch (implied) |
| FR-DEV-8 | If the device under test is hot-unplugged or de-enumerates from the USB bus during a run, the system shall immediately terminate the test, present a suitable error message, and re-run the initial device discovery routine (FR-DEV-1). | M | user decision 2026-06-25 |

## FR-SAFE — Pre-Test Safety Guards

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-SAFE-1 | The system shall not begin a read/write test while any volume belonging to the selected device is mounted by the macOS file system. | M | PB Managing Mounted Volumes |
| FR-SAFE-2 | The system shall verify that all volumes belonging to the selected device are unmounted before starting a test. | M | PB Managing Mounted Volumes |
| FR-SAFE-3 | The system shall acquire exclusive whole-disk access to the device node (e.g., via DiskArbitration claim / `diskutil unmountDisk`) and shall not start a test unless exclusive access is held. | M | ADR Consequences; Action Item 4 |
| FR-SAFE-4 | When a test cannot start, the system shall display a clear error message identifying the actual cause: (a) one or more of the device's volumes are still mounted (instruct the user to unmount them), or (b) the volumes are unmounted but exclusive whole-disk access cannot be acquired because the device node is claimed by another process. | M | PB Managing Mounted Volumes; ADR Consequences; Action Item 4 |
| FR-SAFE-5 | ~~Withdrawn 2026-08-05~~ — see Amendments. Was: a single Mount All / Unmount All control. Superseded by the run owning unmount and acquire. | — | **withdrawn 2026-08-05** |
| FR-SAFE-6 | ~~Reversed 2026-08-05~~ — see Amendments. Was: no implicit mount/unmount as a side effect of starting a test. Starting a test now **does** unmount the selected device's volumes and acquire exclusive access, and releases on completion. FR-SAFE-1/2/3 and NFR-REL-3 are unaffected — what changed is who performs the unmount, not whether it must have happened. | — | **reversed 2026-08-05** |
| FR-SAFE-7 | ~~Moot 2026-08-05~~ — see Amendments. Constrained the state of FR-SAFE-5's control, which no longer exists. The hazard it guarded against (mounting the device under test mid-run, violating NFR-REL-3) is now unreachable: no control can mount a device, and the run holds the claim for its own duration. | — | **moot 2026-08-05** |

## FR-TEST — Test Execution Core

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-TEST-1 | The system shall perform the test as a sequential, in-place **read → write-back → read-verify** cycle over the device's entire addressable range. | M | PB Test Algorithm; ADR Decision |
| FR-TEST-2 | The system shall process the device in block-aligned chunks whose size equals the user-selected I/O size (see FR-CTRL-8), defaulting to 4 MiB. | M | PB Test Algorithm; user decision 2026-06-25 |
| FR-TEST-3 | For each chunk, the system shall read the original data, write the same data back to the same location, then read the freshly written data into a second buffer and compare the two read buffers for differences. | M | PB Test Algorithm |
| FR-TEST-4 | The test shall begin at the first addressable block and proceed sequentially to the last addressable block. | M | PB Test Algorithm |
| FR-TEST-5 | The final chunk shall be sized to match exactly the remaining blocks, rounded up to the device's logical block size, never to an arbitrary byte remainder. | M | PB Test Algorithm |
| FR-TEST-6 | All test I/O shall be performed as raw, uncached, block-level access (e.g., `/dev/rdiskN` with `F_NOCACHE`/`F_GLOBAL_NOCACHE`). | M | PB Test Algorithm; ADR Action Item 5 |
| FR-TEST-7 | The test shall be non-destructive by design: data read from a location shall be the only data written back to that location (no patterns or known-value overwrites). | M | PB Test Algorithm; ADR Trade-off Analysis |
| FR-TEST-8 | When a verify comparison detects a mismatch, the system shall treat that chunk's block range as a failure and handle it per the selected failure-handling mode (see FR-FAIL). | M | PB Test Algorithm; PB Handling I/O Failures |
| FR-TEST-9 | At the start of every run the system shall verify that its reads are not being served from the host buffer cache, and shall report that verification's outcome to the user and in the run report. A failed or inconclusive verification shall **qualify the verify result rather than prevent the run** — the read → write-back refresh remains valid, but fault detection may be unreliable. | M | user decision 2026-08-02 |
| FR-TEST-10 | All test I/O shall begin at an offset that is a whole multiple of **1 MiB** from the start of the device, and any bounded portion of a run shall cover a whole multiple of 1 MiB **unless** it ends at the device's final addressable block. The privileged helper shall enforce both rather than trusting the caller. | M | user decision 2026-08-04 |

## FR-FAIL — I/O Failure Handling

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-FAIL-1 | The system shall provide two user-selectable failure-handling modes, chosen before a run starts: **Stop on first error** and **Log and continue**. | M | PB Handling I/O Failures |
| FR-FAIL-2 | In **Stop on first error** mode, the system shall halt immediately on any I/O failure and report the offending block range. | M | PB Handling I/O Failures |
| FR-FAIL-3 | In **Log and continue** mode, the system shall record each offending block range to a bad-block list and continue refreshing the remainder of the device. | M | PB Handling I/O Failures |
| FR-FAIL-4 | **Log and continue** shall be the default failure-handling mode. | M | PB Handling I/O Failures; ADR sub-decision |
| FR-FAIL-5 | In both modes, the run shall conclude with a report listing every failed block range (see FR-RPT). | M | PB Handling I/O Failures |
| FR-FAIL-6 | The system shall classify and record both hard I/O failures (read or write errors) and verify mismatches as block-range failures. | M | PB Handling I/O Failures; PB Test Algorithm |
| FR-FAIL-7 | The system shall not journal in-flight chunks and shall not support resuming a partially completed run. If a run is halted by a data transfer error (in Stop-on-first-error mode), terminated by device loss (FR-DEV-8), or otherwise interrupted, the system shall report the error and the run must be restarted from the beginning. | M | user decision 2026-06-25 |

## FR-CTRL — Run Control State Machine

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-CTRL-1 | The user shall be able to start a test on the selected device. | M | PB Features; Action Item 10 |
| FR-CTRL-2 | The user shall be able to pause a running test. | M | PB Features |
| FR-CTRL-3 | The user shall be able to resume a paused test from the point of pause. | M | PB Features |
| FR-CTRL-4 | The user shall be able to stop a running or paused test. | M | PB Features |
| FR-CTRL-5 | The user shall be able to restart a test from the beginning. **Met by composition — Stop (FR-CTRL-4) then Start (FR-CTRL-1); there is no dedicated Restart control.** | M | PB Features; **clarified 2026-08-22** |
| FR-CTRL-6 | The system shall enforce valid control transitions via a defined run-control state machine (e.g., resume only from paused, pause only while running). | M | ADR Action Item 10 |
| FR-CTRL-7 | The system shall require the user to select the failure-handling mode (FR-FAIL-1) before a run can be started, and shall keep it **fixed for the whole of the run, including while it is paused** — the same rule as FR-CTRL-8's I/O size. | M | PB Handling I/O Failures; **amended 2026-08-19** |
| FR-CTRL-8 | The system shall provide an **"I/O size"** dropdown control offering the values 1 MiB, 2 MiB, 4 MiB, and 8 MiB, defaulting to 4 MiB, configurable **before a run starts and once one has finished**, and **fixed for the whole of a run, including while it is paused**. A run uses exactly one I/O size for its whole life; testing at a different size is a new run from block 0. | M | user decision 2026-06-25; revised 2026-08-04, 2026-08-14; **revised again 2026-08-19** |
| FR-CTRL-9 | The system shall test only one device at a time; a new run shall not be startable while another run is in progress. | M | user decision 2026-06-25 |

## FR-METR — Metrics Capture & Live Monitoring

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-METR-1 | The system shall measure and maintain the average read throughput and average write throughput during a run, **each divided by the time the device spent performing that operation**, so that the figures describe the device's I/O rate rather than the run's aggregate rate. Read counts the verify read as well as the original, over the time spent on both. | M | PB Features; **revised 2026-09-02** |
| FR-METR-2 | The system shall display read and write throughput in the GUI. | M | PB Features |
| FR-METR-3 | The system shall capture per-chunk read latency statistics, including at minimum the minimum, maximum, and a high percentile (e.g., p99). | M | PB Features |
| FR-METR-4 | The system shall display the read-latency statistics in the GUI. | M | PB Features; Action Item 8 |
| FR-METR-5 | The system shall display test progress and a real-time ETA derived from measured throughput. | M | ADR Trade-off Analysis; Consequences |
| FR-METR-6 | The system should indicate the current chunk/position (e.g., current block offset) during a run. | S | Derived from progress/ETA needs |

## FR-RPT — End-of-Run Reporting

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-RPT-1 | At the end of a run, the system shall produce a report listing every block range that failed (hard I/O error or verify mismatch). | M | PB Handling I/O Failures |
| FR-RPT-2 | The end-of-run report shall include the throughput statistics (average read/write). | M | PB Handling I/O Failures; PB Features |
| FR-RPT-3 | The end-of-run report shall include the read-latency statistics (min, max, p99). | M | PB Handling I/O Failures; PB Features |
| FR-RPT-4 | The report shall convey the run outcome (e.g., completed clean, completed with failures, stopped on error, stopped by user). | M | Derived from FR-FAIL / FR-CTRL |
| FR-RPT-5 | The system shall allow the report (including the bad-block list, throughput, and latency statistics) to be exported to a file in Markdown format for the user's records. | M | user decision 2026-06-25; ADR "auditable" |

## FR-WARN — User Warnings & Honest Framing

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| FR-WARN-1 | Before a run, the system shall warn the user that although the test is intended to be non-destructive, data loss or corruption remains possible, and the device should be backed up before testing. **Qualified 2026-08-09** — the user may suppress this text for subsequent runs; a confirmation identifying the device by model and USB serial then stands in its place, and the text remains available on demand. See Amendments. | M | PB Features; Action Item 10; **qualified 2026-08-09** |
| FR-WARN-2 | The system shall warn the user that this type of testing should be performed only infrequently on NAND devices. | M | PB Features; Action Item 10 |
| FR-WARN-3 | The system shall clearly communicate that a clean pass means "no currently-unreadable blocks were found," not that the drive is healthy. | M | PB What the Test Does and Does Not Prove; Action Item 10 |
| FR-WARN-4 | The system should communicate that the tool acts as both a retention refresher and a hard-fault detector, and that degrading-but-still-correctable blocks cannot be detected at the USB block level. | S | PB What the Test Does and Does Not Prove |

---

## Out of Scope (Functional)

- **SMART / NVMe health polling.** Excluded due to unreliable SAT pass-through on USB-to-SATA bridges. (Possible future fast-follow for USB-NVMe enclosures.) — *ADR Telemetry sub-decision; PB What's Not Included*
- **Pipelined / overlapped I/O.** First release ships the simple one-chunk-in-flight model; pipelining is a later optimization. — *ADR Trade-off Analysis; To revisit*
- **Run history.** Each run is standalone; the system shall not retain a history of previous test runs. (Reports may still be exported per FR-RPT-5.) — *user decision 2026-06-25*
- **Multi-device / queued testing.** Only one device is tested at a time (see FR-CTRL-9); batch or queued testing of multiple devices is not in scope. — *user decision 2026-06-25*
- **Crash-safe journaling & resume.** Removed. The system does not journal in-flight chunks and does not support resuming an interrupted run; any interrupted or aborted run is restarted from the beginning (see FR-FAIL-7). The residual in-flight data-loss window is accepted and covered by the mandatory back-up warning (FR-WARN-1). — *user decision 2026-06-25*
- **Verify-only mode.** Removed. The system performs only the full read → write-back → read-verify cycle. — *user decision 2026-06-25*

## Deferred to Non-Functional Spec

- **Readability / presentation of throughput and latency.** The product brief's "easily readable from the user interface" intent is a usability quality and will be specified in the companion non-functional requirements document. The functional spec only requires that throughput (FR-METR-2) and latency (FR-METR-4) are displayed.

## Amendments to the Baseline

Changes made after the 2026-06-25 baseline. Recorded here so the delta from the
baselined set is auditable rather than silently absorbed into the tables above.

> **Latest: 2026-09-02 — FR-METR-1 revised: throughput is measured over PHASE time**, at the end of
> this section. It reverses an implementation decision taken on 2026-08-18 and closes an ambiguity
> in the baseline text that let two opposite implementations both satisfy it literally. Read that
> entry before concluding the project has gone in a circle.

### 2026-07-30 — FR-SAFE-5 revised; FR-SAFE-6 and FR-SAFE-7 added

**Trigger.** User decision during Step 6 scoping.

**FR-SAFE-5 — revised, and elevated from priority C to M.** Previously: *"The system
should offer the user the option to unmount the device's volumes from within the
application."* Now specifies a **single bidirectional control** whose label and action
track the selected device's mount state ("Unmount All" / "Mount All"), disabled when no
device is selected.

Three substantive changes:
1. **Mounting is now in scope.** The baselined requirement covered unmounting only.
   Mounting was not a requirement at all, and is a genuine addition rather than a
   clarification — a drive left unmounted after a test previously had to be remounted
   through Disk Utility or the Finder.
2. **Priority C → M.** It is now a specified part of the safety UI, not a convenience.
3. **The control's state is specified**, not just its existence, because the label is
   what tells the user which way the action will go. A control whose text and behaviour
   could disagree would be worse than no control on a screen whose job is preventing the
   wrong drive being touched.

**FR-SAFE-6 — added.** Makes explicit what FR-SAFE-4(a) implies: a mounted volume causes
a *refusal with instructions*, never an implicit unmount. Starting a test must never
change the mount state as a side effect. This closes an ambiguity between FR-SAFE-4(a)
and BUILD-PLAN Step 6.2, which described unmounting the whole disk as part of acquiring
access.

**FR-SAFE-7 — added, derived rather than requested.** The control must also be disabled
during a run or while the helper holds exclusive access. Not part of the user's stated
rule, which addressed only the no-selection case, but mounting a device mid-run would
violate NFR-REL-3 directly. Flagged as derived so it is easy to identify and reverse.

### 2026-08-02 — FR-TEST-9 added (run-start cache-bypass verification)

**Trigger.** User decision during Step 7 scoping, proposed by the user in response to the
finding below.

**What was found.** FR-TEST-6 requires uncached I/O and names the mechanism
(`/dev/rdiskN` with `F_NOCACHE` / `F_GLOBAL_NOCACHE`). Step 7 scoping established that
**setting that mechanism cannot be verified by its own return value**: measured 2026-08-02,
`fcntl(fd, F_NOCACHE, 1)` returns `0` on `/dev/null`, a target that plainly does no
raw-disk caching. There is also no `F_GETNOCACHE` — the flag cannot be read back. A zero
return proves the syscall was accepted, not that caching was suppressed.

**Why that gap is serious enough to be its own requirement.** If the buffer cache can
satisfy the verify read of FR-TEST-3, the engine compares buffer A against a cached copy of
buffer A and the comparison succeeds unconditionally. The tool would then report **every**
drive as clean, including a failing one, with no error raised anywhere — FR-TEST-8 and
NFR-REL-8 would both be silently inert. That is the single worst outcome available to a
tool whose purpose is detecting failing NAND, and nothing in the baselined set would have
caught it.

**Why it qualifies the result instead of blocking the run.** The two halves of the product
fail independently. A cached *read* does not prevent the write-back from reaching the
device, so the charge-retention refresh — the other reason this tool exists — still happens
and is still valid. Blocking the run would therefore withhold a working feature to protect
a broken one. Reporting instead preserves the refresh and tells the user exactly which
half of the result they may not rely on.

**Why the report, and not just the UI.** The Markdown export of FR-FAIL / ADR Action
Item 7 outlives the session. A report stating "0 bad blocks" that has outlived the banner
qualifying it reproduces the original silent failure with extra steps, so the qualification
travels with the report.

**Priority M, not S.** Without it the product's primary claim — that it detects hard faults
— can be false with no indication. It is a correctness-of-reporting prerequisite, not a
degradation.

**Consequences elsewhere.** Step 7 builds the mechanism (a pure classifier plus the
helper-side timing harness); Step 8 consumes it at run start and gates the verify result on it;
Step 10 carries the qualification into the exported report; Step 11 surfaces it in the UI;
Step 14's honest-framing warnings are its natural neighbour.

> **Clarified 2026-08-02 (Step 8), because "at the start of every run" was being read as "run
> the check at run start".** The verification is performed **when the device is acquired** — it
> is `fstat` plus the two `fcntl` results on the descriptor — and its verdict is **consumed** by
> the run. There is nothing to re-run: opening the raw node speculatively to ask again is what
> makes DiskArbitration remount the volume ~4 ms later (measured 2026-08-01). It satisfies the
> requirement because the acquire holds that same descriptor continuously from the check to the
> run, and the helper holds at most one device at a time (FR-CTRL-9).
>
> **What Step 8 added is the falsifier's live half.** Each read's throughput is fed into the
> assessment as the run proceeds, and can only ever **downgrade** the verdict — a plausible rate
> is what an uncached read and a slow cache hit look like alike, so it never promotes. Measured
> on the scratch device 2026-08-03: a full run's fastest read was 492,870,060 B/s and the verdict stayed
> `bypassed`. The falsifier was independently shown to fire — a run against an in-memory device,
> under the real clock, is correctly flagged `likelyCached`, because it genuinely *is* answered
> from RAM.

**The open risk was measured the same day, and it was real.** Recorded here because it
changes how the requirement is met, though not what it requires. `scripts/nocache-calibration.sh`
on the scratch device established that a re-read timing comparison **cannot discriminate**: with
`F_NOCACHE` unset, repeated reads of one region took 12.3 ms then ~8.8 ms; with it set,
~8.9 ms throughout. A 4 MiB copy from RAM on the same machine takes 58 µs, so a genuine cache
hit would be ~150× faster than either — the small first-read difference is warm-up, not
caching. The cause is that `/dev/rdiskN` is the **character** device (`crw-`) while
`/dev/diskN` is the block device (`brw-`), and the buffer cache belongs to the block node;
the raw path was never cached, so there was nothing for the flags to suppress.

**The requirement's wording is unaffected** — it specifies what must be verified, never how.
The mechanism becomes structural rather than statistical, because timing turns out to be able
to *falsify* (a read 150× faster than the transport allows proves a cache hit) but not to
*verify* (similar timings are identical whether caching was suppressed or was never
possible). Verification therefore rests on asserting the descriptor is the character device
(`fstat` → `S_ISCHR`), which also catches the one failure that can realistically occur:
opening `/dev/diskN` instead of `/dev/rdiskN`. Timing is retained only as a falsifier.

**A limit this exposed, which no mechanism can close.** Neither the structural check nor any
other host-side test can establish that a verify read came from **NAND**. The drive's own
DRAM/SLC cache sits below every host mechanism, and a read-back moments after a write may
legitimately be served from it. The verify proves the data round-tripped through the device's
I/O path; it does not prove the medium retained it. This is a genuine constraint on what a
clean pass means and belongs with FR-WARN-3's honest framing rather than being carried
silently.

### 2026-08-04 — FR-TEST-10 added; FR-CTRL-8 revised

**Trigger.** User decisions during Step 9 scoping, after a proposal to let the user type a
starting block was rejected.

**FR-TEST-10 — added.** Every I/O begins on a **1 MiB boundary**, and a bounded portion of a run
covers a whole multiple of 1 MiB unless it ends at the device's last block.

**Why 1 MiB, and why this is not a tidiness rule.** It keeps starting LBAs in sync with all four
UI-selectable transfer sizes, and it makes it far more likely that an I/O begins on one of the
device's *physical* block boundaries — 1 MiB alignment implies 4 KiB page alignment and covers
most erase-block sizes. Physical geometry cannot be queried, so this improves the odds rather than
guaranteeing anything, which is exactly how the user framed it.

The consequence that makes it a correctness rule rather than a performance one: a misaligned start
makes the device perform read-modify-write internally, which **depresses measured throughput and
adds wear**. FR-METR-1's throughput figure exists so the user can compare it against the
manufacturer's advertised sustained rate as a wear heuristic (see below). Misaligned I/O would
therefore manufacture the exact signal the measurement exists to detect — a systematic bias toward
"this drive looks worn", on a tool whose output is a judgement about somebody's hardware.

**Why the length rule, and not just the start.** A whole-device run is covered as a sequence of
bounded calls (`TesterProtocol.maximumBytesPerCall`, 1 GiB). If any call covers a length that is
not a whole number of MiB, the *next* call starts misaligned — so enforcing only the start would
let a caller walk itself out of alignment one call at a time. The exemption for a range ending at
the device's final block is FR-TEST-5's short final chunk, which is legitimate and unavoidable:
the scratch device is 1,953,525,168 blocks, which is 953,869 whole MiB plus 1,456 blocks.

**Why the helper enforces it.** NFR-REL-7 — the helper re-checks rather than trusting the caller.
Making a misaligned start unexpressible in the GUI is right, but the GUI is not the only caller:
the CLI gate clients are, and so is anything signed under the Team ID.

**It is self-maintaining for a real run, and that is the point.** Runs always begin at block 0
(FR-TEST-4), and a position reached after any mix of {1,2,4,8} MiB chunks is always an integer
number of MiB. So no transfer-size change can produce a misaligned resume, and the helper's check
is a guard against a *caller*, never against the run's own arithmetic.

**Found immediately, and worth recording.** Step 8's hardware gate requested `1 GiB − 512 KiB` —
deliberately, to force a short final chunk on real media — which is 1023.5 MiB and would have been
**refused** by this rule, roughly 35 minutes into the gate's before-fingerprint pass. Changed to
`1 GiB − 1 MiB`, which still yields 255 full 4 MiB chunks plus a short 3 MiB one, so FR-TEST-5 is
still exercised and the expected chunk count is unchanged at 256.

**FR-CTRL-8 — revised.** Previously the I/O size was "configurable before a run starts and **fixed
for the duration of that run**". It is now also configurable **while a run is paused or stopped**,
and a resumed run continues from its point of pause using the newly selected size. Fixed only
while actively running.

> **The sentence above about resuming was withdrawn on 2026-08-14** — a size change now *ends* the
> run. This entry is left as the dated record of what was decided then; see the 2026-08-14 entry
> below for what replaced it and why.

Two consequences follow, both of which the metrics design already had to satisfy for other
reasons:

1. **Progress must be measured in bytes, not chunks.** A size change alters how many chunks remain,
   so a chunk-denominated percentage would jump at the moment of the change. *(Still required
   2026-08-14, for its other reason: a bounded diagnostic run reports the fraction of the drive it
   covered.)*
2. **Read-latency statistics span the sizes used.** An 8 MiB read takes roughly twice as long as a
   4 MiB one, so a run whose size changed has a bimodal latency distribution. The statistics
   **keep accumulating** rather than resetting (user decision 2026-08-04): a drive that produced
   one 30-second read at 4 MiB is showing retry behaviour that matters regardless of what was
   selected afterwards, and resetting would delete that evidence. The run report records which
   sizes were used.

   > **Superseded 2026-08-14.** A size change ends the run, so no run's statistics span two sizes
   > and the question no longer arises. The reasoning above was weighed and answered rather than
   > overlooked — see the 2026-08-14 entry.

**A slider was considered and rejected** for the progress display: a slider implies the thumb can
be dragged, and the starting block is never user-selectable. A progress bar with a live percentage
says only what is true.

### 2026-08-05 — FR-SAFE-5 withdrawn; FR-SAFE-6 reversed; FR-SAFE-7 moot; FR-SAFE-4(a) remedy revised

**Trigger.** User decision during Step 9's UI work, on reviewing the shipped main window.

> *"For the production version of this tool, I can see no reason for the 'Unmount All' button, the
> 'Acquire exclusive access' button and the 'Release' buttons… What I expected was to be able to
> select a drive and immediately start a test run. The software should automatically unmount and
> acquire exclusive access to the drive as part of the test run itself."* — user, 2026-08-05

**FR-SAFE-6 — reversed.** It read: *"The system shall not mount or unmount any volume implicitly as
a side effect of starting a test. Mounting and unmounting shall occur only in response to explicit
user action through the control of FR-SAFE-5."* Starting a test now **does** unmount the selected
device's volumes and acquire exclusive access as part of the start transition, and releases on
completion, cancellation or failure — after which macOS remounts the volumes on its own.

**FR-SAFE-5 — withdrawn.** The single Mount All / Unmount All control is removed along with the
acquire and release controls. Its no-selection and during-run states (FR-SAFE-7) go with it.

**FR-SAFE-4(a) — remedy revised, not the requirement.** The system must still identify the actual
cause when a test cannot start. What changes is the instruction: where (a) previously told the user
to unmount the volumes themselves, the system now attempts the unmount, and reports and aborts if
it cannot — for example a volume held busy by another process. The distinction FR-SAFE-4 exists to
preserve, between "still mounted" and "unmounted but the node is claimed elsewhere", is unaffected.

**What does not change, and this is the point.** FR-SAFE-1, FR-SAFE-2, FR-SAFE-3 and **NFR-REL-3**
are untouched: no block write may occur unless every volume is unmounted **and** exclusive
whole-disk access is held. Unmount-then-acquire as part of starting satisfies that exactly. The
reversal is about *who performs the unmount*, never about whether it must have happened.

**Why the reversal is sound, given FR-SAFE-6 was itself a deliberate addition (2026-07-30).**

1. **The premise for elevating FR-SAFE-5 to M has lapsed.** The stated rationale was that *"a drive
   left unmounted after a test previously had to be remounted through Disk Utility or the Finder"*.
   Steps 6 and 7 then measured the opposite: releasing an `O_EXLOCK` open or a `DADiskClaim` makes
   DiskArbitration remount the volume within milliseconds. Confirmed from the shipped Release button
   on 2026-08-05. There is nothing for a Mount All control to do.
2. **The deliberate-confirmation role passes to FR-WARN-1/2/3**, which are M and must be
   acknowledged *before a run*. An explicit unmount click is a confirmation step in disguise; the
   warnings are one on purpose.
3. **It removes a class of defect rather than relocating it.** Tying the claim's lifetime to a UI
   selection produced a state where the app believed no device was held while the helper held one,
   greying out the only control that could give it back. A claim owned by the run cannot drift from
   the run.

**Sequencing, and a constraint on it.** The controls stay until **Step 11**, which owns the start
and terminal transitions, and their removal is gated on **Step 14**'s warnings existing — removing
the explicit unmount before there is any confirmation step would leave the product briefly *less*
guarded than either the current design or the intended one.

**Four GUI decisions recorded with it, none of them a requirement change.**

- **The device list's Refresh button is removed.** No requirement ever specified it; FR-DEV-7's
  live refresh is driven by IOKit arrival/departure and already keeps the list current. It was also
  the one control that let a user rebuild the list *during* a run, which is precisely what
  FR-DEV-7's freeze exists to prevent.
- **The helper's claim follows the selection.** Deselecting a drive, or selecting a different one,
  releases it — holding exclusive access to a device the UI does not name as selected is a mismatch
  between what the product shows and what it controls. Correspondingly, **the selection is frozen
  while a run is active**, since changing it would otherwise release the device under an active
  write. Both are interim behaviours that Step 11 subsumes when Start takes ownership of the claim.
- **The app has exactly one main window.** The main scene became a `Window` rather than a
  `WindowGroup`, which removes `File ▸ New Window`. A second main window would have carried its own
  device list and its own selection while sharing one exclusive claim, so the two could have named
  different drives while only one was held — **NFR-USE-3's hazard**, on the screen whose whole job
  is stopping the wrong drive from being written to. No requirement asked for a second window; this
  removes the means to create one rather than adding a rule against it.
- **Quitting or closing the main window during a run asks first, and quitting stops at the call
  boundary.** The dialog offers *Cancel and Quit* / *Continue Testing*; *Cancel and Quit* issues no
  further work, waits for the privileged call already in flight to return, releases the device, and
  then terminates. It deliberately does **not** claim to stop the run: there is no cancellation of
  a privileged call until FR-CTRL-4's machinery exists (Step 11), and a control that says "stop"
  without stopping is a capability claimed rather than held.

  Recorded as a decision rather than as a new requirement, because the territory belongs to
  **FR-CTRL** from Step 11 — at which point stopping *is* a capability and this behaviour becomes
  one branch of the run-control state machine rather than a rule of its own. What it rests on today
  is already required: **FR-FAIL-7** (an interrupted run cannot be resumed, so ending one by
  accident costs the whole run) and **NFR-REL-5** (terminate cleanly, issue no further writes,
  release the node). Quitting without asking was never *unsafe* — the helper releases a claim when
  the connection that took it goes away — so what this adds is deliberateness and an acknowledged
  release, not a safety property the product previously lacked.

### 2026-08-06 — when a BSD name may be used, and when it may not (no requirement change)

**Not an amendment**, and it changes no requirement text. Recorded because the surrounding work
that day — moving the test hardware and every gate script onto serial numbers — states the rule in
one direction only, and read alone it would justify stripping the BSD name out of the UI. That
would be a regression: FR-DEV-6 names it as identifying information and it earns its place.

> *"I like the idea of showing the BSD name anywhere live drive data is being displayed because it
> offers one more piece of identity disambiguation information. I just don't ever want to refer to
> drives by their BSD name for any purpose that might become stale upon unplug/re-plugs or reboots
> (like build plans, scripts, previous test results, etc.)."* — user, 2026-08-06

**The rule, and the test that generates it.** A BSD name is a **locator**, not an **identity**: it
is assigned at enumeration and names a different drive after a replug or a reboot. So the question
is never "is a BSD name allowed here?" but:

> **Does this statement outlive the enumeration that produced it?**

| lifetime | rule | examples |
|---|---|---|
| **Live** — read while the enumeration is still current | **Show it.** It is a real extra axis of disambiguation, it is what ties this window to `diskutil` and `/dev/rdiskN`, and it is checkable against the physical machine in the moment. | The device list row, the selected-device detail, the raw-device path, a live metrics heading, an `os_log` line about work in flight. |
| **Persisted** — read after that enumeration may have gone | **Never as the identity. Use the USB serial.** | BUILD-PLAN and PROGRESS, gate scripts and their command lines, the exported run report (FR-RPT), release notes, anything a person may copy into a shell later. |

Both halves matter. **Showing both is better than showing either**: the serial answers *which
drive is this?* across time, the BSD name answers *which of the things in front of me right now?*
— and a live surface that shows both lets a user cross-check one against the other. Where a
persisted artefact records a BSD name at all, it must be **labelled as the locator it was at the
time**, never presented as the answer to "which drive was tested?".

**What this constrains.** FR-DEV-6 and NFR-USE-3 are satisfied by showing BSD name, model, serial
and capacity together — that is the current UI and it should stay. **FR-RPT** is on the other side
of the line: the exported report outlives the session, so the drive it names must be identified by
serial (Step 10, and see BUILD-PLAN Step 16's release-note item for what a USB serial actually
names). Step 14's warnings are likewise persisted in the user's memory of what they agreed to, so
they identify by model and serial — with the BSD name available beside it as the locator, which is
useful precisely because the user is looking at the machine while they read it.

### 2026-08-06 — FR-DEV-3 confirmed under challenge (no change)

**Not an amendment.** FR-DEV-3's text is unchanged and its priority is unchanged. Recorded here
because the requirement was put to the user with a specific hazard in front of it, and a reader
who meets that hazard in BUILD-PLAN should know the question was asked and answered rather than
overlooked.

**The trigger.** A reboot renumbered this machine's drives (see BUILD-PLAN, "Test hardware"), and
the default selection — FR-DEV-3's first usable device, in FR-DEV-2's BSD-name order — landed on a
22 TB drive with Backup and Time Machine mounted. Both requirements were satisfied exactly as
written; what changed was which physical drive "first" names.

> *"FR-DEV-3 is perfect as written. I do not want to go down the road of trying to divine user
> intentions."* — user, 2026-08-06

**Why this is the same rule the tool already follows.** The alternatives all require the app to
prefer one drive over another — removable over fixed, unmounted over mounted, smaller over larger
— and every one of them is a guess about which drive its owner considers expendable. That is the
error FR-WARN-3 and the throughput-reporting decision (2026-08-04) exist to prevent, in a new
place: a judgement the tool is not entitled to make, presented as something it knows. A default
that guessed would be *more* dangerous than a graded throughput figure, because it would look
authoritative at the moment a user is choosing what to write to.

**What follows from it.** With FR-DEV-3 fixed, nothing upstream narrows the selection, so
**FR-WARN-1/2/3's acknowledgement carries the whole weight** — and the warnings must identify the
drive by model and **USB serial number**, never by BSD name, since a name can have moved since the
list was drawn. Recorded against Step 14, and it is why Step 11's removal of the explicit unmount
control is gated on Step 14 existing rather than merely sequenced after it.

### 2026-08-06/07 — four GUI decisions from Step 10 (no requirement change)

**Not amendments.** No requirement text changes. Recorded because each was taken from the user
exercising the shipped app, and three of them touch a requirement closely enough that a reader
would otherwise wonder whether it had been broken.

**1. The live metrics panel no longer retains a finished run — and FR-METR is still satisfied.**
Step 10 gave the finished run its own window with the full bad-block list and a Markdown export
(FR-RPT-1/5). The panel under the device list kept displaying the last run's figures indefinitely,
because `runProgress` returns them until a new run replaces them.

> *"I see no reason to retain the Last Run pane since all the information is redundant and the
> separate window & file exporting is far more valuable."* — user, 2026-08-06

**FR-METR-2/4/5/6 are M and are unaffected**: they require throughput, latency, progress and ETA to
be displayed **during** a run, and that display is untouched. What was removed is the *post-run*
retention, which no requirement asks for — and no report exists while a run is under way, so there
is nothing redundant about the live half. The idle panel now points at the report window, because a
placeholder that only said "nothing is running" would read as the result having been lost.

**2. Closing the main window quits the app.** Step 9 made the main scene a `Window` and left the
app running when it closed, reasoning that the Window menu brings it back. Observed in the product,
that leaves the app alive and invisible while the helper may still hold a claim — a drive
unmounted, with no UI to release it. An interim fix used
`applicationShouldTerminateAfterLastWindowClosed`, which fires only when *no* window remains, so
the behaviour depended on whether a panel opened earlier was still up:

> *"I don't think that this is an intuitive user experience. I think closing the main window should
> always try to terminate the app."* — user, 2026-08-06

The main window's close is now the quit request itself. It **cannot bypass the during-a-run
confirmation** — that refuses the close before AppKit can terminate — so FR-FAIL-7's protection of
an un-resumable run is unaffected.

**3. A failed unmount is undone.** `DADiskUnmount` leaves already-unmounted volumes unmounted when
one volume refuses, stranding a multi-volume drive half-dismounted:

> *"if any volume unmount operation fails for any reason, just post an error message with the error
> code (stated in english if available) and remount any volumes that did unmount successfully."*
> — user, 2026-08-06

FR-SAFE-5's control is withdrawn and Step 11 deletes it, so this is recorded as a decision rather
than a requirement — but **the behaviour outlives the control**: Step 11's Start owns
unmount → acquire → run, and its abort path reaches the same state with no manual control at all.
Carried as an inherited note on Step 11.

**4. And a measured fact that constrains anything which unmounts.** `DADiskUnmount` can report
**success while a volume is still mounted**, and the mount table lags its callback. Neither is
inferable from the API's own signal; both were found only by running the app and reading the
unified log. Any code that unmounts must verify the mount table, and must re-read it until it
settles rather than trusting the first look. This is the same shape as FR-TEST-9's origin —
`fcntl(F_NOCACHE)` returning 0 on `/dev/null` — and for the same reason: **an API accepting a
request is not the request having had its intended effect.**

> **Sharpened 2026-08-09 — the mechanism is narrower than this, and the narrower form is the
> actionable one.** Everything above remains true and its guidance still stands. What was not
> known when it was written is *why* the success signal lies.
>
> **`DADiskUnmount` with `kDADiskUnmountOptionWhole` on a physical disk unmounts that disk's
> DIRECT PARTITIONS ONLY.** It does not reach volumes inside an APFS container on the disk, and it
> reports success with no dissenter having skipped them. Measured on a GPT drive carrying
> exFAT + APFS + HFS+, from `diskarbitrationd`'s own log: `unmounted disk, id = /dev/disk8s2,
> success` and `id = /dev/disk8s4, success`, and **no line at all for the APFS volume on the
> synthesized disk** — while the app logged that it had unmounted all three.
>
> So the volume in the 2026-08-06 observation (`1TB_Samsung`, APFS on synthesized `disk7`) was
> never unmounted rather than slow to unmount, and no amount of re-reading the mount table would
> ever have seen it clear.
>
> **What this changes for anything that unmounts.** Verifying the postcondition is necessary but
> not sufficient — a whole-disk unmount *cannot succeed* on an APFS drive, so a Start sequence
> built on one would abort every run on the most common macOS filesystem. **Unmount each mounted
> volume by its own device node**, from `DiscoveredDevice.mountedVolumeBSDNames`: a volume that is
> mounted is by definition in the mount table, so it can always be enumerated and always has a
> node. Mounting is the other way round and keeps the whole-disk option — the mount table cannot
> list the volumes that are *not* mounted, so "mount every mountable volume" has nothing to
> enumerate.
>
> **Why it stood for three steps.** Every write gate targets the scratch drive, whose only volume
> is exFAT — a direct partition. The one drive the apparatus is permitted to touch cannot exhibit
> the defect, so no gate could have caught it and none did. It surfaced only when a purpose-built
> fixture carrying an APFS container was created to exercise a *different* control.
>
> Recorded here because the broad statement above is what a reader would otherwise act on, and it
> would lead them to build the re-read loop and stop — which is precisely what happened. Full
> account in `progress/step-10.md`, "the unmount rollback, verified (2026-08-09)"; the fix is
> commit `9d1f3d3`. FR-SAFE-1/2/3 and NFR-REL-3 were never at risk: the helper evaluates
> `DeviceAccessPrecondition` independently on the acquire path and refuses with `volumesMounted`,
> which is what kept this a wrong message rather than an incident. **Keep that independence.**

### 2026-08-09 — FR-WARN-1 qualified; FR-WARN-2/3/4 examined and unaffected

**Trigger.** User decision during Step 14's scoping, taken before a line was written. The
substance, the reasoning and the safety argument are recorded in the **NFR document's 2026-08-09
entry** (NFR-USE-4 qualified); this entry exists so a reader of FR-WARN is not left to discover the
change somewhere else, and to state which of the four requirements it actually touches — because it
is one of them, not all four.

**The change in one line.** The three warnings move into a **modal raised by pressing Start**
(Proceed / Cancel) carrying a **"Don't show this warning again"** checkbox, recorded per logged-in
user. Where the text is suppressed, Start raises a one-line confirmation naming the drive by model
and USB serial instead. **The text becomes suppressible; the deliberate act does not.**

| | |
|---|---|
| **FR-WARN-1** | **Qualified.** It is the one of the four with an explicit *"Before a run"* timing clause, so suppression genuinely alters what it requires. Annotated in the table above. |
| **FR-WARN-2** | **Unaffected.** *"shall warn the user that this type of testing should be performed only infrequently on NAND devices"* carries no per-run timing clause. A user who has been warned has been warned; the text stays available on demand. |
| **FR-WARN-3** | **Unaffected, and demonstrably so.** *"shall clearly communicate that a clean pass means…"* is discharged **after** the run as well as before it: Step 10 put it in `RunReport.headline` (*"Completed — no currently-unreadable blocks were found"*), in `RunReportMarkdown.whatThisDoesNotProve` and on the result screen. None of those is suppressible. |
| **FR-WARN-4** | **Unaffected**, same reason as FR-WARN-3 — the dual-role framing is in the exported report, which is the copy that gets forwarded and re-read months later. |

**Why the distinction is worth the space.** The instinct on reading "the warnings become
suppressible" is to annotate all four and move on. Three of them are already satisfied by an
artefact the user cannot switch off, and marking them as weakened would misrepresent the product's
actual guarantees in the document that is supposed to be the record of them. It is the same care as
the 2026-08-06 BSD-name entry: the rule has two halves and stating only one of them would license a
regression.

### 2026-08-14 — FR-CTRL-8 revised again: a size change ENDS the run

**Trigger.** User decision during Step 11 increment 4's scoping, on being asked how the I/O size
reaches each call of a whole-device run.

> *"The transfer size dropdown menu should be disabled during an active run. However, upon either a
> cancel or pause command, the transfer size dropdown should be enabled again. If the user changes
> the transfer size, the previous performance metrics should be cleared and started fresh."*
> — user, 2026-08-14

The first two sentences were **already** FR-CTRL-8 as revised 2026-08-04 and change nothing. The
third reverses that revision's second consequence.

**FR-CTRL-8 — revised.** The dropdown remains configurable before a run and while a run is paused or
stopped, and fixed while actively running. What changes is what happens next: **changing the size
while paused ends the run** rather than resuming it at the new size. A run therefore uses exactly
one I/O size for its whole life, and testing the drive at a different size is a new run from
block 0.

**This reverses the 2026-08-04 decision that read-latency statistics keep accumulating across a
size change**, and that decision's reasoning is worth restating because it was a good one: *a drive
that produced one 30-second read at 4 MiB is showing retry behaviour that matters regardless of what
was selected afterwards, and resetting would delete that evidence.* The counter-argument accepted
here is that a p99 computed over two populations describes neither, and that the evidence is not
deleted — it belongs to a run that has ended and been reported.

**Why this shape rather than a metrics-reset call**, decided on measurement rather than preference:

1. **It cannot be done app-side at all.** Percentiles do not compose and a minimum cannot be
   un-seen — the exact reason Step 11 increment 3 moved the accumulators onto the claim instead of
   having the app do arithmetic.
2. **It cannot be done by releasing and re-acquiring mid-pause.** macOS remounts the volumes ~4 ms
   after a release (measured Step 6), which is why the claim is held through a pause.
3. **So the alternative was a new protocol method and a bump to v12**, plus a session split into two
   accumulator lifetimes — the failure log and progress span the run, throughput and latency span
   the size — which would make every report carry figures at two scopes and have to say which is
   which.

Ending the run instead costs none of that: the claim is released, the session dies with it, and the
next Start begins with clean accumulators **by construction** — the property Shape A was chosen for
(*"a fresh claim starts empty… rather than because somebody remembered to clear a slot"*).

**What it costs.** The 2026-08-04 clause *"a run resumed after a size change continues from its point
of pause using the newly selected size"* is withdrawn. There is no resume across a size change. This
returns FR-CTRL-8 to BUILD-PLAN Step 11's original wording — *"fixed for the run's duration"* — by a
different route and for a different reason.

**Consequences already absorbed.** `RunSequenceResult.ioSizesUsed` holds exactly one element, so
`RunReport.latencySpansMultipleIOSizes` is now permanently `false` — correctly, because the product
can no longer produce a run that spans two sizes. Byte-denominated progress (2026-08-04's first
consequence) is **unaffected and still required**, for its other reason: a bounded diagnostic run
must report the fraction of the *drive* it covered.

**Built in:** the control is Step 11 increment 6; the sequencer that takes one fixed size per run is
increment 4 (`c8bcc2a`).

---

### 2026-08-19 — FR-CTRL-8 revised a third time: the pre-run controls are fixed for the WHOLE run

**Trigger.** The controls were built to FR-CTRL-8 as it read after 2026-08-14 — the I/O-size
dropdown live while paused, changing it ending the run behind a confirmation — and then **looked at
on real hardware, with a run actually paused**, during Step 11 increment 6's human checklist.

> *"Having seen it in real life, I no longer like the idea of those two controls having different
> behavior after pausing the test. The user should either be able to change both or neither."*
> — user, 2026-08-19

**FR-CTRL-8 — revised.** The dropdown is configurable **before a run starts and once one has
finished**, and is **fixed for the whole of a run, `paused` included**. The clause *"and while a run
is paused"*, added 2026-08-04 and kept by the 2026-08-14 revision, is **withdrawn**.

**FR-CTRL-7 — amended to match**, which is the point of the change: the failure-handling mode
already behaved this way (FR-FAIL-1: *"chosen before a run starts"*), and now the two controls state
one rule instead of two.

**Why both went to the DEAD side rather than both to the live side.** Making them agree the other
way was considered and costed first, and it does not work:

- **The I/O size cannot resume across a change.** Percentiles do not compose and a minimum cannot be
  un-seen, so a run spanning two sizes reports figures describing neither. That is the whole of the
  2026-08-14 amendment and it is unaffected by this one.
- **The failure mode *can* resume across a change** — measured against the code, not assumed: it is
  passed per call, it is a stored property on `RunSequencer` set once at `start()`, and it
  contaminates no measurement, because it changes what happens *on* a failure rather than how bytes
  are read or written. Two things stop it anyway. `RunReport.failureMode` is a **single field taken
  from the last call's reply**, so a run that logged-and-continued for hours and then switched would
  be reported as `stopOnFirstError` throughout — the `ioSizesUsed` problem again, fixable only by
  widening the report. And **`stopOnFirstError` selected after failures already exist has no defined
  meaning**: stop now, because errors exist, or stop at the next one? A control whose meaning depends
  on run history is worse than one that is unavailable.

So "both live" meant either one control ending the run and the other not — the asymmetry that
prompted the change — or buying an ambiguity with no principled answer and paying for it with a
wider report. **Both dead is the consistency that costs nothing.**

**What it costs the user.** Changing either control mid-run becomes **Stop → change → Start** rather
than change-then-confirm. Three deliberate acts instead of two, and the Stop is itself the
deliberate act that the confirmation was standing in for.

**What it deleted.** The confirmation dialog built earlier in the same increment — `IOSizeChangePrompt`,
its alert, `RunController.endRunForIOSizeChange()`, two log routes, and three test suites — because
with the control dead for the whole run **no state can reach it**. *Nothing untriggerable is built in
advance*: a sound mechanism behind a trigger that never fires looks exactly like a broken one.

**What is unaffected.** The 2026-08-14 amendment's substance — a run uses exactly one I/O size for
its whole life, and testing at another size is a new run from block 0 — is unchanged and is now
enforced by a simpler mechanism. `RunReport.latencySpansMultipleIOSizes` stays permanently `false`.
Byte-denominated progress is untouched.

**Built in:** Step 11 increment 6.

---

## Open Questions

None outstanding — all questions from iterations 1–2 have been resolved (see *user
decision 2026-06-25* annotations throughout), and the 2026-07-30, 2026-08-02, 2026-08-04,
2026-08-05, 2026-08-06, 2026-08-09 and 2026-08-14 amendments above are recorded rather than open.

### 2026-08-22 — FR-CTRL-5 clarified: met by composition, and the dedicated control removed

**What changed.** Nothing about the requirement's substance. FR-CTRL-5 asks that *the user shall be
able to restart a test from the beginning*, and they can: **Stop, then Start.** The row now says so,
because a reader who went looking for a Restart button and did not find one would otherwise conclude
the requirement was unmet.

**What was removed.** Step 11 increment 8 built a dedicated Restart control in full — a fourth
button, a ninth run-control state (`restarting`), a confirmation carrying a discard warning that
suppression could not reach, and a release-and-re-acquire so the new run's accumulators were its own
rather than the discarded run's. It was walked at the keyboard on 2026-08-22 and **passed all seven
of its human-checklist items.** It was then removed, the same day, at the user's decision.

**The reasoning, which is worth keeping because it applies to more than this control.** Stop then
Start reaches the *identical* end state: the claim goes back, the drive is re-acquired, the pre-run
gate is answered, and the run begins at block 0. The only behavioural difference is that Stop
produces a report for the abandoned run, which must be dismissed before Start — and since the report
became a window-modal sheet earlier in the same increment, that dismissal is forced anyway. So the
dedicated control offered **a second route to one outcome**, at the cost of a command, a state, a
purpose dimension on the pre-run dialog, and 222 references across sixteen files.

> A requirement is a capability, not a control. Building a control per requirement is how a state
> machine acquires states that exist only to carry an intent from one half of an operation to the
> other — which is exactly what `restarting` was.

**What it bought, measured rather than claimed.** The worst-case window minimum is unchanged at
613 pt (the deletion earlier the same day did that work). The suite lost 16 tests and one suite, and
`scripts/.test-floor` was reset deliberately rather than allowed to fail silently: 1045 → 1029 is
exactly the 5 pre-run-dialog tests and the 11-test Restart suite, and 132 → 131 is exactly that
suite. The probe went from 34 render cases to 31.

**Not affected.** The helper was never involved — its three mentions of "restart" are about launchd
and about FR-FAIL-7 — so the recorded helper source hash is unchanged and Step 10's three hardware
gates stand.


### 2026-08-23 — the negotiated link speed moves before the run; the standing backup advice is deleted

Two user decisions, taken together because one displaces the other. **No requirement changes**; one
prior *design decision* is partly overturned and one is discharged elsewhere, and both are recorded
here so a reader does not have to reconstruct them from source comments.

**1. The negotiated USB link speed is shown in the Selected device pane, before a run.**

The stated reason: *"if I did not get the expected link speed, then there is no point in starting
the test."* That is a decision about **whether to run at all**, and the tool had no way to inform it
— the number appeared only once a run was under way.

This was not a matter of moving a label. The link speed came from the helper's `deviceProfile`,
which **requires a device to be held**, and a device is claimed at run start. The app therefore
reads the IORegistry `Device Speed` key itself, at enumeration, through the same upward search it
already uses for `USB Serial Number` — unprivileged, no claim, no XPC. `TesterProtocol.version`
stays at **12** and the recorded helper source hash is unchanged, so Step 10's hardware gates stand.

> The consequence, stated plainly: **one fact now has two sources.** The pane shows what the app
> read at enumeration; the report shows what the helper read at claim time. They read the same key
> the same way, so they agree unless the link renegotiated in between — and a replug, the ordinary
> cause, produces a new registry object and a fresh enumeration anyway. **The report remains the
> authority for the persisted record.** A log line comparing the two was considered and rejected as
> noise (user decision, same date).

**2. The link speed is no longer in the live metrics panel — partly overturning 2026-08-04.**

The 2026-08-04 decision put the link speed *beside* measured throughput, because judging a drive
means comparing the measured rate against the advertised sustained figure **after accounting for
the negotiated link**, and that needs both numbers at once. That reasoning is intact and is still
honoured where it matters most: `RunReportView.measurementRows` prints both in one block, and the
report is the copy that gets exported, kept and re-read.

What is overturned is the **live** side-by-side, on the grounds that it was redundant once the same
number appears before the run, and that the metrics panel is not free — it competes for vertical
space in a window with a 700 pt budget. FR-METR-1/2/4/5/6 are unaffected: they require throughput,
latency, progress, ETA and position to be displayed, and all five still are.

**3. The standing backup advice is deleted from the Selected device pane.**

It read *"Testing can cause data loss. Please make sure any important files on the test drive are
backed up before starting a test."* It was the product's **second** copy of FR-WARN-1, added
2026-08-10; the first is the pre-run dialog.

**FR-WARN-1 is still met.** Its text reads *"Before a run"*, and the pre-run dialog is what
discharges it — the pane line never did. The 2026-08-09 qualification is also unaffected: a user who
has suppressed the full warning still gets a confirmation identifying the device, and the full text
remains available on demand. What changes is that a suppressed user no longer meets a standing
backup sentence anywhere in the main window, which is precisely what suppression was asked for.

`PreRunWarningText.standingBackupAdvice` was deleted with it, along with the four tests that pinned
its wording. Leaving a tested string that nothing renders is the failure mode this project has
already paid for twice: **a test that cannot fail is not a check**, and a constant no view reads is
not a message.

**What it was verified with, and where the cover actually is.**

The suite went 1029 → 1025, exactly the four deleted wording tests; `scripts/.test-floor` refused
the drop and was reset deliberately. 13/13 gate clients type-check. The worst-case window minimum is
**unchanged at 613 pt** — `content-starting` renders neither changed row, and both panes are
floor-bound, so neither the added row nor the two deletions move it.

**No unit test covers the new read, and none can**: `IOKitDeviceEnumerator` needs hardware. The
mutation round measured that rather than assuming it — a misspelled registry key and a pane wired to
a constant both **survived the full 1025-test suite**. The detector is the live-hardware `devices`
render, and it caught all three mutations that alter what is displayed.

> **One declared not-caught.** Changing the `?? -1` fallback to `?? 4` — reporting an unreadable
> link as 10 Gb/s — survived both the suite *and* the render, and was predicted to. Every USB device
> on this machine reports a `Device Speed`, so the fallback arm is never taken here and a dishonest
> one is invisible. It was made observable only by breaking the read at the same time, which
> rendered "10 Gb/s" where "—" belonged. **The honest sentinel is unverified on this hardware and
> the render `devices-unmounted` is the nearest standing check** — its fixture drive is now the one
> device in the harness that reports no link speed, so the "—" is at least visible somewhere.

**Confirmed against an independent instrument.** `scripts/usb-speed-check.sh` reads the same key
straight out of `ioreg` and agreed with the app exactly: the 4 TB PSSD T5 EVO reports code 3,
SuperSpeed 5 Gb/s. The feature earned itself on its first render — that drive is 10 Gb/s-capable and
is negotiating half of it, which is the situation the change exists to expose.

### 2026-09-02 — FR-METR-1 revised: throughput is measured over PHASE time

**Trigger.** The user asked why the displayed write rate was about half the displayed read rate, was
shown that the 2:1 came from the *cycle's shape* rather than from the drive, and concluded that the
figures were answering the wrong question.

> *"I no longer want this application to reflect the same read and write speeds as Apple Activity
> Monitor. Instead, I want the application to report the actual measured average read and write
> speeds for the i/o's themselves."* — user, 2026-09-02

**FR-METR-1 — revised.** Read and write throughput are each divided by **the time the device spent
performing that operation**, not by the run's elapsed working time. Read pools the original read and
the verify read over the time spent on both.

**The baseline text did not have to change to permit either reading, which is the real defect being
fixed.** It said *"the average read throughput and average write throughput during a run"* and named
no denominator, so the phase-time implementation satisfied it literally until 2026-08-18, and the
wall-clock implementation satisfied it literally afterwards. The revision states the denominator so
that a third reading cannot be adopted without amending this row.

#### Why this is not a reversion to the 2026-08-18 defect

It reverses that decision, and the record has to say why the project has not gone in a circle.

On 2026-08-17 a bug was reported: *"our speed measurements are way off. Reported read speeds are
about 50% above actual and reported write speeds are over 3x above actual."* Against the 4 TB T5 EVO
the app showed 375.8 MB/s read and 418.9 write where DriveSpeed and Activity Monitor — agreeing with
each other exactly — showed about 245 and 122. That became protocol v12.

**Nothing was miscounted then and nothing is miscounted now.** The complaint was that the figures did
not reconcile with other tools, and reconciliation was adopted as the objective. That objective is
withdrawn. A tool that exists to characterise a *device* should report what the device did while it
was working: a drive that writes at 419 MB/s and spends 29% of the run writing has a write speed of
419 MB/s, and reporting 122 describes this program's duty cycle rather than the user's hardware.

The same 1.5× and 3.4× discrepancies are therefore back, and are now **the intended reading**. What
makes that defensible rather than a repeat is that the reader is told: `ThroughputFraming.definition`
states the denominator and names the tool these figures will not match, on the panel, the report
sheet and the exported Markdown, from one string. An undisclaimed figure 3.4× what another window
shows is how the original report happened; the disclaimer is not commentary on this change but the
half of it that makes the other half safe. It is asserted by
`RunReportTests.theDefinitionWarnsThatTheFiguresDoNotMatchAnOutsideObserver`, which was written when
it turned out that deleting the sentence outright left the whole suite green.

#### What did NOT change, and why

**FR-METR-5/6 and the ETA.** `coverageBytesPerSecond` still divides by running time and remains the
ETA's denominator. A phase rate has no idea how much of a run is not I/O, so an estimate built on one
cannot converge, and NFR-PERF-6 requires convergence. This is now the only displayed-adjacent rate on
that denominator, and `metrics-check.sh` asserts it separately for exactly that reason.

**FR-METR-2, FR-METR-3/4, FR-RPT-2/3.** Unaffected in wording. The same three figures are displayed
in the same three places under the same labels.

**NFR-PERF-3.** `hostOverheadFraction` divides host time by device I/O time and is untouched.

**D9 — measured, never graded.** Unaffected, and re-examined rather than assumed. The advertised-rate
comparison was deleted from the panel on 2026-08-17 partly because the wall-clock write read 122 MB/s
against an advertised ~460 — 27%, which "reads as a dying drive". At phase time it reads about 419
against that same ~460, roughly 91%, so **that particular argument no longer holds**. The decision
stands on the reason that never depended on the denominator: an advertised figure is a pure
sequential read or write, a cycle interleaves read, write and verify at 1–8 MiB, and 91% of a rating
earned on a different workload is not 91% of anything.

#### The consequences worth knowing before reading a panel

**`R-W-R-C speed` no longer equals Write, and now reads about a third of its neighbours on a healthy
drive.** It was added five days earlier, in this same increment, on the argument that it read
identically to Write on a clean run and that a divergence therefore meant something. That equality
held only while both divided by running time. It is a per-cycle rate beside two per-phase rates, so a
flawless run on the T5 EVO reads about `Read 376, Write 419, R-W-R-C 130`. **A row a third the size
of its neighbours on hardware with nothing wrong is exactly the shape of the 2026-08-17 report**,
which is why the definition paragraph leads with the healthy case before naming the gap.

**Write is legitimately above Read.** That drive writes faster than it reads, and the wall-clock pair
hid it behind an exact 2:1 that came from the cycle rather than the hardware.

**What replaced the equality is stronger.** All three displayed rates share one denominator, so on a
clean run they satisfy an identity exactly, with no tolerance:

    1 / R-W-R-C  =  2 / Read  +  1 / Write

It is the *residual* that carries the meaning: a `.verifyMismatch` spends time in R-W-R-C's
denominator and contributes nothing to its numerator, so R-W-R-C falling below what Read and Write
predict is a retention signal specifically. This replaced `metrics-check.sh`'s `read ≈ 2 × covering`
band, which needed a ±10–20% window; the identity is asserted at 2% on hardware and at floating-point
exactness in a unit test. A mutation reverting R-W-R-C to running time moves it by 0.2% and is
caught — the old band would have missed the same defect by a factor of fifty.

#### Protocol v14, and the reason it needs more care than a bump usually does

**Both replies kept their arity** — 22 and 13. Slots 14 and 15 stopped carrying the wall-clock pair
and carry the phase rates; slot 17 kept its name and changed its denominator. Every previous version
changed shape somewhere, so a mismatched app and daemon failed to decode and something said so.

**A v13 app talking to a v14 daemon decodes cleanly and displays wrong numbers**, low by the ratio of
running time to phase time, with nothing in the reply to reveal it. When the constant moved, exactly
one test in 1092 failed — the compiler had nothing to object to. The handshake in `HelperConnection`
is the only guard, so reinstalling the daemon before any hardware gate or checklist walk is a
correctness requirement here rather than hygiene.

#### Protocol v15 (Step 12 chunk 3, 2026-09-05) — a run can end because the DEVICE went away

`RunOutcomeCode.deviceLost` is the fifth ending, and it is neither the user's doing nor the drive's
failure (FR-DEV-8). Before it existed the helper had no way to say what had happened, so a drive
that dropped off the bus was reported as a drive with **2,095,104 bad blocks** — what the reply
actually said on 2026-08-06.

The cycle reply gains **one argument**, `deviceLossPhaseCode` (23), and `0` on every other ending.
The block the run died at travels in the existing `interruptedAtBlock` slot, because it is the same
quantity — *where the run stopped* — and the outcome code has always been the discriminator for what
that means. The app keeps the readings apart: `resumeBlock` and `deviceLostAtBlock` are each `nil`
unless their own code arrived, and **never both non-nil**, because one is a place a run may restart
from and the other explicitly is not (FR-FAIL-7).

**This bump restores the property v14 lost.** The arity changed, 22 → 23, so a v14 app cannot decode
a v15 reply at all and the mismatch is loud again rather than silent — it broke four gate clients
and a dozen fixtures, which is the compiler doing work the handshake had to do alone last time. That
is luck rather than design: the field was needed. The handshake stays the guard that is not allowed
to depend on it.

### 2026-09-06 — what "immediately terminate" means when two detectors disagree (no requirement change)

**Not an amendment**, and FR-DEV-8's text is unchanged. Recorded because Step 12 chunk 4 implements
the word **immediately** as a wait of up to three seconds, and that needs to be a decision on the
record rather than a discrepancy someone finds later.

**Device loss is detected twice, and the two detectors see different things.**

| | sees | cannot see |
|---|---|---|
| **Route (a)** — the helper's `pread`/`pwrite` returns `ENXIO` | **where** the run died: the block, and which of read / write-back / verify was in progress | **anything at all while the run is paused** — a paused run issues no syscalls, so no `errno` can arrive |
| **Route (b)** — DiskArbitration's removal callback | **that** the drive went, in every state including paused | where the run had got to |

Acting on route (b) the instant it fires would satisfy "immediately" and would **discard route (a)'s
detail on every ordinary unplug**, because the reply is normally milliseconds behind the callback.
The phase in particular is the one fact that changes what a person should do: a drive that vanished
during the **write-back** is the only case where this tool held the chunk's only copy of the
original and had not finished putting it back. So the run waits — briefly — for the detector that
can say so.

**The wait is bounded and it does not fail open.** Three seconds, then the run ends on route (b)
alone. Silence is not evidence the drive came back: treating it that way would leave a paused run
holding an exclusive claim on a device DiskArbitration has already said is gone, which is the exact
failure FR-DEV-8 exists to prevent. And where nothing is in flight — a paused run — there is no
reply that *can* arrive, so the wait is skipped entirely and the termination is immediate in the
plainest sense.

**What the app must not claim.** If the deadline expires, the helper is still inside the blocking
call it never answered, and a second message on that connection is not delivered until the call
returns (measured 2026-08-04). The release is therefore issued but **not waited for**, and the app
does not report that the drive was released — it records that the claim's fate is unknown. The
recovery is real without being asserted: if the claim is still held, the next acquisition is refused
with the helper's own reason. Wedging the run in `finishing` instead would freeze the device list
and block uninstall over a drive that is not attached, which serves nobody.

**Three seconds is not a measurement.** It was chosen to be uncontroversially generous — once the
engine classifies `ENXIO` it ends the run at that chunk rather than finishing the slice — and only
a person pulling a real drive out of a real port can say what the interval actually is. That is
Step 12's chunk 7.

### 2026-09-06 — the report names WHICH detector accounted for the loss (no requirement change)

**Not an amendment**, and neither FR-DEV-8 nor the FR-RPT requirements change. Recorded because
Step 12 chunk 5 puts a distinction into a persisted document that the requirements do not ask for,
and the reasoning belongs on the record beside the entry above.

FR-DEV-8 asks for a terminated run and an honest error. A report that said only *"the drive
disappeared"* would satisfy it. The reason chunk 5 says more is that **the two detectors leave the
run knowing different amounts, and the difference decides what a person should do next**:

| what accounted for the loss | what the report can say | a write-back may be unfinished |
|---|---|---|
| route (a)'s reply | the block, and the phase | only if the phase was **write-back**, or one this build cannot name |
| route (b), run **paused** | nothing was in flight | **no** |
| route (b), deadline expired | the helper never answered | yes |
| neither | nothing said when | yes |

**The paused row is the one that justifies the other three.** A single hedged sentence covering all
four would tell somebody whose run was paused — with provably no I/O outstanding — that a chunk of
their drive may hold partly written data. That is a false alarm in a document they keep, and a
reader who finds one has been taught to discount the ones that are real. The rule this follows is
the one FR-TEST-9's cache-bypass statement already follows: **say what was established, say what was
not, and never let the second borrow the language of the first.**

**An unrecognised phase reads as unsafe.** A helper newer than this app can name a phase this build
cannot map; that is not evidence the write-back completed, and it is reported as *cannot be ruled
out* rather than as a phase name the app would be guessing at.

**Where it sits in the exported Markdown is a requirement in itself.** The account goes below
FR-TEST-9's cache-bypass statement — nothing may come between the outcome line and whether the check
behind it can be trusted — and above everything else, because it is the only part of the document a
reader cannot reconstruct once the drive is no longer attached.

### 2026-09-07 — FR-DEV-8's error message, and the run that produced none (no requirement change)

**Not an amendment.** FR-DEV-8's three obligations are unchanged: terminate the run, present a
suitable error message, re-run discovery. Recorded because chunk 6 settles *what counts as the
message*, and because implementing it found a path on which the requirement was **not being met at
all**.

**The report is the message.** No separate dialog is raised on the ordinary path — not because a
dialog would be wrong, but because raising both flags two entries in `AppModel.presentedModals`, and
the quit policy refuses ⌘Q outright while more than one is flagged. Satisfying FR-DEV-8 with a second
modal would have broken NFR-QUIT's guarantee on the new feature's normal path. **A requirement met in
a way that breaks another requirement is not met.**

**The path that produced nothing.** A run whose device left during the very first call, with the
helper never answering it, had no reply — therefore no report, therefore no message. FR-DEV-8's
second obligation was silently unmet on exactly the run where it matters most: that first call
covers a whole slice with read, write-back and verify inside it, so it is where a write-back is most
likely to have been in flight. It is now an alert, and the alert says three things in this order —
what happened, whether the data may be affected, and what to do — because a person who has just
pulled a cable knows the first already.

**A third fact reaches the user for the first time: whether exclusive access could be confirmed as
given back.** It is not a new requirement; it is a consequence of NFR-REL-9's release running on a
connection that is still blocked by the call that went quiet. Only the deadline-expired ending
implies it, and both surfaces state it **only** for that ending — an over-claim would tell a paused
run, whose release completed normally, that the drive might still be held.
