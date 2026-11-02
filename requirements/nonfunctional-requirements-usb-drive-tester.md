# Non-Functional Requirements: USB Drive Retention & Hard-Fault Tester

**Status:** Baselined
**Date:** 2026-06-25
**Baselined:** 2026-06-25
**Last amended:** 2026-09-02 (NFR-INST-4 rehomed — the Full Disk Access check moves to the start of a run)
**Source documents:** [product-brief-usb-drive-tester.md](product-brief-usb-drive-tester.md), [ADR-001-usb-drive-tester.md](ADR-001-usb-drive-tester.md)
**Companion document:** [Functional Requirements](functional-requirements-usb-drive-tester.md) (Baselined 2026-06-25)

## Purpose & Scope

This document specifies the **non-functional requirements** — the quality attributes and constraints the system must satisfy (how well it does what the functional spec defines). It deliberately does **not** restate behaviors; those live in the functional spec, which is referenced here by ID (e.g., `FR-ARCH-5`).

## Conventions

- Each requirement has a unique ID of the form `NFR-<AREA>-<n>`.
- "**shall**" denotes a mandatory requirement; "**should**" a recommended one.
- **Priority** uses MoSCoW: **M** (Must have for first release), **S** (Should have), **C** (Could have / later).
- **Source** cites the originating statement in the product brief (PB), the ADR, the functional spec (FR), or a noted decision.

## Quality Attribute Areas

| Area code | Description |
|-----------|-------------|
| PERF   | Performance & efficiency |
| REL    | Reliability & data integrity |
| SEC    | Security & privilege model |
| USE    | Usability & honest presentation |
| COMPAT | Platform & device compatibility |
| MAINT  | Maintainability & testability |
| OBS    | Observability & logging |
| INST   | Installation & distribution |

---

## NFR-PERF — Performance & Efficiency

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| NFR-PERF-1 | Peak buffer memory for a run shall be bounded to approximately 2× the selected I/O size (one original-read buffer + one verify-read buffer) and shall **not** scale with device capacity. | M | PB Test Algorithm; ADR Scalability |
| NFR-PERF-2 | The helper shall process the device as a bounded-memory stream of chunks so that arbitrarily large (multi-terabyte) devices can be tested without proportional memory growth. | M | ADR Option A Scalability |
| NFR-PERF-3 | Throughput shall be **device-bound, not host-bound**: the per-chunk compare, metrics, and bookkeeping overhead shall remain negligible relative to the wall-clock time of the underlying raw read → write → read I/O, such that overall run time is dominated by device I/O rather than host processing. | S | ADR Trade-off Analysis (serialized I/O) |
| NFR-PERF-4 | The GUI shall remain responsive (no UI thread blocking) throughout a run; all privileged I/O and heavy work shall run off the main thread / in the helper. | M | PB Project Objective (monitor progress); ADR Decision |
| NFR-PERF-5 | Live metrics (throughput, latency, progress, ETA) shall refresh at least once per second during an active run. | S | FR-METR-2/4/5 (presentation cadence) |
| NFR-PERF-6 | The displayed ETA shall be derived from measured throughput and shall update continuously, converging toward the actual remaining time as the run progresses. | S | ADR Trade-off Analysis (real ETA); FR-METR-5 |
| NFR-PERF-7 | Capturing per-chunk read-latency statistics (min/max/p99) shall be performed with constant memory (e.g., streaming/approximate percentile) and shall not materially reduce throughput. | S | FR-METR-3 |

## NFR-REL — Reliability & Data Integrity

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| NFR-REL-1 | Under uninterrupted operation, the tool shall be **logically non-destructive**: every successfully processed block shall contain, after the run, exactly the bytes it contained before the run (bit-for-bit). | M | PB Test Algorithm; FR-TEST-7; ADR Trade-off Analysis |
| NFR-REL-2 | The write-back for each chunk shall write exactly the bytes read from that chunk; correctness of the write shall be confirmed by the read-verify comparison before the chunk is considered complete. | M | PB Test Algorithm; FR-TEST-3 |
| NFR-REL-3 | The tool shall never issue block writes unless all of the device's volumes are unmounted **and** exclusive whole-disk access is held. | M | PB Managing Mounted Volumes; FR-SAFE-1/2/3 |
| NFR-REL-4 | The in-flight data-loss window shall be bounded to at most one chunk — the chunk currently being written — consistent with the no-journaling decision. | M | ADR Decision; FR-FAIL-7 |
| NFR-REL-5 | On stop, halting error, or device loss, the helper shall terminate cleanly, issue no further writes, and release the device node without leaving the helper in an inconsistent state. | M | FR-DEV-8; FR-FAIL-7 |
| NFR-REL-6 | A device-side error, device removal, or malformed condition shall not crash the GUI; the GUI shall surface the error and return to a usable state (re-running discovery where applicable). | M | FR-DEV-8 |
| NFR-REL-7 | The helper shall validate all parameters received from the GUI (device identity, offset, length, alignment) and reject any request that is out of range or misaligned before performing privileged I/O. | M | ADR Cons (client validation) |
| NFR-REL-8 | The verify comparison shall detect any single-bit difference between the written and re-read buffers. | M | PB Test Algorithm |
| NFR-REL-9 | While a run is actively executing, the app shall prevent idle system sleep (e.g., via an `NSProcessInfo` idle-system-sleep power assertion) so that long-running runs — which cannot be resumed (FR-FAIL-7) and may take many hours — are not interrupted by the Mac sleeping. The assertion shall be released when the run pauses, stops, completes, or fails. | M | ADR Trade-off Analysis (multi-hour runs); FR-FAIL-7; user decision 2026-06-25 |
| NFR-REL-10 | When the user pauses a run (FR-CTRL-2/3), the helper shall settle at a chunk boundary with no write in flight, leaving the device in a consistent state before the pause is acknowledged. | M | FR-CTRL-2/3; NFR-REL-4; user decision 2026-06-25 |

## NFR-SEC — Security & Privilege Model

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| NFR-SEC-1 | Elevated privileges shall be confined to the helper; the GUI shall run wholly unprivileged (principle of least privilege). | M | ADR Decision; FR-ARCH-2 |
| NFR-SEC-2 | The helper shall accept privileged commands only over the authenticated XPC connection and only after validating that the calling client's code signature chains to Apple's anchor and was issued under the expected **Team ID**. (The bundle identifier is not separately pinned; an Apple-anchored Team-ID match is the accepted bar.) *(Corrected 2026-11-02, Step 16's chunk 6, to what the code pins: `anchor apple generic and certificate leaf[subject.OU] = "5JC55GTLZA"`, `HelperIdentity.codeSigningRequirement`, by the user's decision of 2026-10-09. A Team-ID match without the anchor can be met by a home-made certificate. It said "Bundle identifier and Apple anchor are not separately pinned; Team-ID match is the accepted bar.")* | M | ADR Cons; FR-ARCH-4/5; user decision 2026-06-25 |
| NFR-SEC-3 | The helper shall expose the minimum XPC interface necessary to perform its function and shall reject unrecognized or malformed messages. | M | ADR Cons; NFR-REL-7 |
| NFR-SEC-4 | The application and helper shall be code-signed, notarized, and run under the macOS hardened runtime. **Not met by release 1.0, by the user's decision of 2026-10-09:** both are code-signed and run under the hardened runtime, and neither is notarized, because there is no paid Apple Developer Program membership (`progress/step-16.md`, *Finding, 2026-10-09*). | M | ADR Pros (notarizable) |
| NFR-SEC-5 | The helper shall be installed, updated, and removed solely via `SMAppService`; the design shall not rely on setuid binaries or deprecated privileged-helper mechanisms. | M | ADR Decision; Option C rejection |
| NFR-SEC-6 | The tool shall operate entirely locally; device contents shall never be transmitted off the host nor written to logs or reports. | M | Derived (privacy of user data) |
| NFR-SEC-7 | The application and helper shall request only the entitlements required for their function. | S | ADR Pros (least privilege) |

## NFR-USE — Usability & Honest Presentation

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| NFR-USE-1 | Throughput and latency shall be presented in an easily readable form, with clear units (e.g., MB/s, ms) and human-friendly formatting. | M | PB Features ("easily readable"); deferred from FR-METR (user decision 2026-06-25) |
| NFR-USE-2 | Progress shall be conveyed clearly during a run, including percent complete, current position, and the live ETA. | M | FR-METR-5/6 |
| NFR-USE-3 | The currently selected device shall be unambiguously identified (e.g., BSD name, model, capacity) so the user cannot accidentally test the wrong device. | M | PB Upon launch; FR-DEV-6 |
| NFR-USE-4 | Pre-run warnings (back up first; infrequent on NAND; clean pass ≠ healthy drive) shall be presented prominently before a run starts, and the user shall be required to act deliberately before any run begins. The user may suppress the **warning text** for subsequent runs; the **deliberate act may not be suppressed** — where the text is suppressed, a confirmation identifying the device by model and USB serial number shall stand in its place. Suppression shall be recorded per logged-in user and shall be reversible from within the application. | M | PB Features; FR-WARN-1/2/3; **qualified 2026-08-09** |
| NFR-USE-5 | Error messages shall be specific and actionable, naming the actual cause and the corrective step (e.g., which volume to unmount, or that the device node is claimed). | M | FR-SAFE-4; FR-DEV-8 |
| NFR-USE-6 | The honest-framing messaging shall be presented such that a clean pass cannot reasonably be mistaken for a health certificate. | M | PB What the Test Does and Does Not Prove; FR-WARN-3/4 |
| NFR-USE-7 | The exported Markdown report shall be well-structured and human-readable (headings, a clear pass/fail outcome, and tabulated bad-block ranges and statistics). | S | FR-RPT-5 |
| NFR-USE-8 | The GUI should follow macOS accessibility expectations on a best-effort basis — leveraging SwiftUI's built-in accessibility (Dynamic Type, sufficient color contrast) and, in particular, never conveying pass/fail status by color alone. A full accessibility audit is not a v1 release gate. **Screen-reader (VoiceOver) support is out of scope — removed 2026-08-11; see Amendments.** | S | Derived (macOS HIG); user decision 2026-06-25; **VoiceOver removed 2026-08-11** |
| NFR-USE-9 | The main window shall fit a 13.3-inch Apple Silicon Mac at **1280x800 with the Dock showing** — a 700 pt window — without clipping content and without requiring the user to resize it. **1280x800 is the only scaling it is held to**; 1152x720 is not maintained after 2026-09-24. Its minimum size shall be **derived by measuring the laid-out view hierarchy**, rather than asserted as a constant or taken from a declared minimum that a control may not honour, **and the window shall not resize below it** — no height the user can drag the window to may cut its content off. | S | user decisions 2026-08-19, 2026-08-20 and **2026-09-24**; Step 11 increment 7; see Amendments |

## NFR-COMPAT — Platform & Device Compatibility

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| NFR-COMPAT-1 | The executables shall be Apple-Silicon-native (arm64). | M | PB Project Objective; ADR Context |
| NFR-COMPAT-2 | The application shall target macOS Tahoe (macOS 26) and later as its minimum supported OS. *(Kept as the target by the user's decision of 2026-10-12; testing has run on both macOS 26 and macOS 27 — the amendment of that date.)* | M | PB Project Objective; ADR Context |
| NFR-COMPAT-3 | The application shall be built with Xcode and Swift, with the GUI implemented in SwiftUI. | M | PB Project Objective; ADR Decision |
| NFR-COMPAT-4 | The tool shall support USB mass-storage-class devices, covering both NAND-flash media and rotational HDDs (including SATA-to-USB bridged drives). | M | PB Goal; ADR Context |
| NFR-COMPAT-5 | The tool shall use the device-reported logical block size and shall correctly support at least 512-byte and 4096-byte logical blocks. | M | PB Test Algorithm; FR-DEV-5; FR-TEST-5 |
| NFR-COMPAT-6 | The tool shall support large-capacity devices (multi-terabyte) using 64-bit block offsets and counts, with no capacity-related limits short of the device's own. | M | ADR Scalability |
| NFR-COMPAT-7 | The tool should operate correctly across USB link speeds (e.g., USB 2.0 and USB 3.x), deriving timing and ETA from measured throughput rather than assumed speed. | S | ADR Trade-off Analysis (measured ETA) |

## NFR-MAINT — Maintainability & Testability

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| NFR-MAINT-1 | The GUI and helper shall be cleanly separated by a well-defined, versioned XPC protocol so each can evolve independently. | M | ADR Decision |
| NFR-MAINT-2 | Core test-algorithm logic (chunking, final-chunk sizing, verify, metrics, failure classification) should be unit-testable independently of privileged hardware access, via an abstraction over the raw device (e.g., a simulated/in-memory device). | S | Derived (testability of FR-TEST/FR-FAIL) |
| NFR-MAINT-3 | The project shall build reproducibly from the Xcode workspace, producing both the unprivileged app and the privileged helper targets. | M | ADR Action Item 1 |
| NFR-MAINT-4 | The codebase should follow idiomatic Swift conventions and be organized so the trust boundary (privileged vs. unprivileged code) is obvious in the source layout. | S | Derived (ADR trust boundary) |

## NFR-OBS — Observability & Logging

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| NFR-OBS-1 | The application and helper shall log significant events (run start/stop, failure-mode selection, failed block ranges, device connect/loss, helper registration) to the macOS unified logging system (`os_log`). | S | Derived (diagnosability) |
| NFR-OBS-2 | Logs shall be sufficient to diagnose an interrupted or failed run after the fact, while never recording device contents. | S | NFR-SEC-6; FR-FAIL-7 |

> **2026-09-30 — how long "after the fact" is, measured (Step 15's audit, F1; user decision the
> same day).** On macOS 27.0.1 (26A434) the unified log keeps this subsystem's lines for **about one
> to three days**: two days after Step 13's walk read many of them, three of its 2026-09-28 lines
> were left, while the store as a whole reached back to 2026-09-08. The subsystem's logging configuration is
> the default (`INFO PERSIST_DEFAULT`), and `log config` has no setting for a lifetime. So within
> that window a run is reconstructed from the log; after it, from the run's exported report, which
> carries the device (serial, and BSD name at run time), the outcome and the failed block ranges.
> Step 15's gate exports its log evidence the same day for the same reason. The cause — a short
> lifetime macOS gives these lines — is the best fit, not proven: `progress/step-15-event-audit.md`,
> section 4. *What would invalidate it:* a macOS major or minor release, or a change to the
> subsystem's logging configuration.

## NFR-INST — Installation & Distribution

| ID | Requirement | Priority | Source |
|----|-------------|----------|--------|
| NFR-INST-1 | The helper shall register via `SMAppService`, and the GUI shall report registration status clearly, including guiding the user when approval is required (e.g., Login Items in System Settings). | M | ADR Decision; Action Item 2 |
| NFR-INST-2 | The application shall be distributable as a notarized, hardened-runtime build that launches without Gatekeeper warnings on a clean supported system. **Not met by release 1.0, by the same decision:** the build has the hardened runtime and is not notarized, so macOS refuses its first open until the user approves it, which `RELEASE_NOTES.md` explains. | M | ADR Pros (distribution) |
| NFR-INST-3 | The tool shall provide a clean way to unregister/remove the privileged helper. | S | Derived (lifecycle of SMAppService daemon) |
| NFR-INST-4 | The application shall require **Full Disk Access** for its privileged helper in order to open a USB device's raw node, and shall **detect** whether that permission has been granted, report its absence before a run is attempted rather than as a run failure, and guide the user to System Settings › Privacy & Security › Full Disk Access. | M | **Measured 2026-08-01** — see Amendments |

---

## Amendments to the Baseline

Changes made after the 2026-06-25 baseline. Recorded here so the delta is auditable
rather than silently absorbed into the tables above.

### 2026-08-01 — NFR-INST-4 added (Full Disk Access)

**Trigger.** Measured on real hardware during Step 6, not anticipated by the ADR, the
build plan or either requirements set.

**What was found.** The privileged helper's
`open("/dev/rdiskN", O_RDWR | O_EXLOCK | O_NONBLOCK)` on an **unmounted, uncontended**
external drive failed with `EPERM`. `tccd` logged, at that instant:

```
Handling access request to kTCCServiceSystemPolicyAllFiles,
  from Sub:{com.arc3solutions.USBDriveTester}
  Resp:{…USBDriveTester.Helper, euid=0}
  ReqResult(Auth Right: Denied (Service Policy))
kTCCServiceSystemPolicyRemovableVolumes denied by TCC
```

**Running as root is not sufficient.** Raw access to a removable device is gated by TCC,
and a LaunchDaemon has no grant of its own. TCC attributes the request to the **app**
bundle, so the grant belongs to the containing application and travels with it.

**Why nothing caught it sooner.** Step 6 is the first step in which the helper opens a
device at all — Steps 1–5 never did. The exclusivity semantics measured on 2026-07-30 were
obtained with `sudo` from Terminal, which inherits **Terminal's** TCC grant; those
measurements remain valid for what they measured (exclusivity), but they never established
that a *daemon* could open the device, because a daemon was never the thing being tested.

**Why it is M, not S.** Without it the tool cannot perform its primary function at all: no
raw open means no read, no write-back and no verify. It is a hard prerequisite, not a
degradation.

**Why detection is part of the requirement, not just documentation.** The failure surfaces
as `EPERM` from a privileged process, whose natural reading is that the drive or the cable
is at fault — the user is sent to diagnose hardware when the fix is a checkbox. NFR-USE-5
already requires errors to name the actual cause; NFR-INST-4 additionally requires the
condition to be surfaced *before* a run is attempted, in the same spirit as NFR-INST-1's
guidance for helper approval.

**Consequences elsewhere.** Step 16's clean-machine test must include it — a fresh Mac
denies this by default, so a machine that has already been granted access would give a
false pass, exactly the hazard NFR-INST-2's clean-system clause exists to avoid.

---

### 2026-08-05 — NFR-PERF-3 measured (no wording change)

**Not an amendment to the requirement.** NFR-PERF-3's text is unchanged and remains qualitative —
"device-bound, not host-bound", with no fixed percentage (resolved 2026-06-25, Open Question 1).
Recorded here because *"NFR-PERF-3 has never had a number"* was true from the baseline until Step 9
and is written into several places in the build plan; anyone reading this document should know it
is no longer true, and what the numbers are.

Measured on the designated scratch device (Samsung T5, serial `12345686DAA9`) in the
**product's own run path** — not from an external CPU observation, and
not from the gate's SHA-256 fingerprint, which is what the 36–39% figure quoted during Step 8
actually was. Swept across all four I/O sizes of FR-CTRL-8 (`scripts/metrics-check.sh`, 0
failures). At the 4 MiB default with the device moving ~470 MB/s:

| | |
|---|---|
| per-chunk compare + metrics + bookkeeping, ÷ device I/O wall-clock | **2.55%** → the run is **97.4% device-bound** |
| whole daemon's CPU | **4.22% of one core**, cross-checked by an independent `ps` sampler peaking at 8.5% |

**Host cost follows bytes moved, not chunk count.** Across an 8× range of I/O size, µs/MiB varied
1.32× while µs/chunk varied 8.65×. A larger I/O size therefore does **not** reduce it.

**The requirement is satisfied on every transport this product is likely to meet, and the margin
shrinks as transports get faster.** Because the cost is per-byte, its share of run time rises in
proportion to throughput: ~10.9% at USB 3.2 Gen 2×2 and ~20.6% at USB4/Thunderbolt. Host work would
equal device time near 18.4 GB/s; the daemon would saturate one core near 11.1 GB/s. Neither is
reachable over USB mass storage today. This is carried as a **release-note item** for Step 16 —
BUILD-PLAN Step 16, detailed step 7 — because "device-bound" is a claim that weakens with faster
hardware and the notes should say so rather than imply it is unconditional. *(2026-11-02: `RELEASE_NOTES.md` says so, from the release build's figures of 2026-11-01, one session across all four I/O sizes: 3.126% and 5.390% of one core, scaled to about 25% and 44% at 3.8 GB/s, labelled not measured.)*

---

### 2026-08-09 — NFR-USE-4 qualified: the warning text becomes suppressible, the deliberate act does not

**Trigger.** User decision during Step 14's scoping, taken before a line was written.

> *"This tool may be utilized by people who test drives professionally and the warning could really
> get annoying."* — user, 2026-08-09

**What changed.** The three mandatory warnings are now shown in a **modal raised by pressing Start**
(Proceed / Cancel) rather than occupying the main window, and that modal carries a **"Don't show
this warning again"** checkbox recorded **per logged-in user**. NFR-USE-4 previously required the
warnings before every run with no exception, and BUILD-PLAN Step 14 said so twice — once in its
gate and once in a risks note reading *"they must gate the Start action each run (the spec says
'before a run starts,' not 'once')."* Both are rewritten rather than left standing beside code that
contradicts them.

**What did NOT change, and it is the half that carries the safety property.** Suppressing the text
does not suppress the act: Start then raises a one-line confirmation naming the drive by **model and
USB serial** (Proceed / Cancel). This is deliberate and it is the reason the requirement is
*qualified* rather than *weakened*.

**Why that distinction is load-bearing here of all places.** FR-DEV-3 selects the first usable
device in FR-DEV-2's BSD-name order, confirmed under challenge on 2026-08-06 and unchanged. The FR
document's entry for that decision concludes that **"the entire mitigation sits in Step 14's
warnings"**, and BUILD-PLAN Step 11's removal of the explicit `Unmount All` / `Acquire` controls is
gated on this step for the same reason: after it, the default selection is one deliberate click from
a write. **Re-measured on 2026-08-09, that default is the 22 TB Seagate with Backup and Time Machine
mounted** (serial `00000000NT17XBRA`), rendered through the app's own enumerator rather than
reasoned about. A warning that could be switched off to nothing would hand that hazard back. A
warning that can be switched down to *"Start testing 22.00 TB Seagate Expansion HDD, S/N
00000000NT17XBRA?"* does not — and identifies the drive by the axis that survives a renumbering,
which the paragraphs themselves did not.

**NFR-USE-6 is untouched by the suppression, and that is checkable rather than asserted.** Step 10
already put the honest framing in the report (`RunReportMarkdown.whatThisDoesNotProve`) and on the
result screen (`RunReportView`), and those are not suppressible. A user who never sees a pre-run
warning again still cannot read a clean pass as a health certificate, because the copy that outlives
the session is the one that carries it.

**Scope of the suppression.** Per logged-in user, global across drives — the stated case is somebody
who tests many drives, so a per-drive flag would leave the dialog appearing on exactly the runs they
want it gone for. It lives in the **app's** `UserDefaults`, never the helper's: the helper runs as
root, so anything it persisted would be system-wide and would silently apply to every account on the
machine. Reversible from the Privileged Helper & Diagnostics window — a setting with no way back is
one the user cannot undo without editing a plist.

---

### 2026-08-11 — NFR-USE-8: screen-reader (VoiceOver) support removed from scope

**Trigger.** User decision, 2026-08-11, given during Step 14's accessibility audit (increment 6) and
before that increment's keyboard session was run. **The instruction was to remove the requirement;
no rationale was given, and none is invented here.** What follows records the effect.

**What changed.** NFR-USE-8 no longer asks for VoiceOver labels, and the product makes **no claim to
work with a screen reader**. Nothing about VoiceOver is verified, and no gate depends on it.
BUILD-PLAN Step 14's detailed step 4 and its Verification Gate both named VoiceOver; both are
rewritten rather than left standing beside a requirement that no longer says it — the same treatment
the 2026-08-09 entry gave the two places that contradicted the suppression decision.

**What did NOT change, and it is most of the requirement.** NFR-USE-8's absolute — *never convey
pass/fail status by colour alone* — is untouched, and so is Dynamic Type and colour contrast. That
absolute is the half with a v1 gate behind it, and it was **audited and passed on 2026-08-11**
across every status-bearing surface in both appearances, by rendering each one and converting it to
greyscale. It is also now the only part of NFR-USE-8 with a test behind it
(`RunReportPresentationTests`, six mutations, six caught).

**Accessibility code already in the app is kept, and that is deliberate.** Removing a requirement is
not a reason to make the product worse at something it already does. What remains:

- Seven decorative glyphs marked `.accessibilityHidden(true)` (2026-08-11) — they duplicate adjacent
  text, so exposing them was noise either way.
- The device row's combined element and spoken label, and `MountControlState.accessibilityLabel`.
- `DeviceListView`'s use of a real `List` rather than a hand-drawn one, which keeps ↑/↓ keyboard
  navigation as well as screen-reader semantics. **Keyboard navigation is not affected by this
  amendment** and remains a reason that choice stands.

These are retained voluntarily and are no longer requirement-driven, so nothing needs to verify
them and no future step inherits an obligation to.

**What this costs, stated rather than discovered later.** A blind or low-vision user cannot be told
this tool works for them, and if that is ever revisited the work is larger than re-adding a line to
this table: it would need the audit this amendment cancels, on every surface, with a person at the
keyboard each time.

### 2026-09-25 — NFR-USE-9's worst case is the shipped window's 615 pt (no wording change)

**User decision, 2026-09-25:** *"Change the running height spec from 614 to 615."* Step 11's re-walk
that day read the shipped window's running floor at **615 pt**: 1 pt above the probe's worst case,
`starting` at six drives, 614, and 15 above its `running`, the relation the old build's 557 had
(2026-09-22 and 2026-09-23). The probe does not explain it. The window's worst case of record is now
**615**, and it clears 1280x800 by **85 pt**.

`window-fit-check.sh` is unchanged. It measures the probe, prints 614 and holds that against the
700 pt budget; it has no 614 of its own to change. The shipped window keeps its 2 pt allowance over
the probe, so the gate's 614 and the real window's 615 agree.

*Shown on* the app installed 2026-09-24 18:01:53 from `77275be`, on macOS 27.0 (26A428). *What
would move 615:* any edit to a view source, `WindowMetrics` or the probe; another install; a new
Xcode or macOS major or minor release, but not a point release *(reworded 2026-09-30, `CONSTRAINTS.md` §2)*.
*(⚠️ 2026-10-05: another install came — Step 15's chunk 5, 09:40, from `cae1d91` — so 615 is a
reading of the previous build and is not re-shown on this one. No view source and no `WindowMetrics`
changed since `77275be`; `tools/ui-probe`'s diff is its two `prepare` closures.)*
*(⚠️ 2026-10-09: two more since — Step 16's chunk 2 edited a doc comment in `ContentView.swift`,
a view source, comment only (*Owed* (g)), and this clause was not annotated at that edit; and
Step 16's chunk 4 installed the release build at 13:10:48. 615 stays a reading of the 2026-09-24
build, not re-shown since.)*
*(2026-11-01: and chunk 5g installed artefact `71393567…` at 11:25:35. Still not re-shown here.)*

### 2026-09-24 — NFR-USE-9: 1280x800 is the only target, and the window may not be dragged shorter than its content

**Two user decisions, taken together on 2026-09-24, on one finding.** Step 11's chunk 11 re-walk
failed item 6 on the Xcode 27 build on 2026-09-23. Below about 600 pt the run report sheet was
taller than the window left room for, and at the idle floor it hung **20 pt** below the window.
The next day's headless diagnosis found the fault outside the sheet. **The Xcode 27 / macOS 27
build's window drags down to its declared minimum**, the `contentMinSize` that SwiftUI builds from
each pane's `.frame(minHeight:)`. The build the 2026-08-20 amendment below was measured on stopped
instead at the height the drive list's table would lay out at. The table still refused to go below
about 104 pt, and the declaration still asked it for 46. So the window could be dragged into a band
**46–57 pt tall** in which its content was cut off. In that band:

- the drive-count heading sat under the title bar;
- the idle metrics box lost its bottom edge;
- the root stack, which the report sheet takes its size from, was taller than the window.

Not bisected between Xcode, the SDK and the OS; all three moved together between 2026-09-15 and
2026-09-19.

**First: 1280x800 is the only target.** The requirement has named 1280x800 since 2026-08-20. But
the 2026-08-24 note below kept 1152x720 alive as a standing claim, *"fits outright"*, and the gate
kept a row for it. Every few points the worst case moved had to be argued again against a margin of
5 pt, at a scaling nobody had committed to. **1152x720 is not maintained after 2026-09-24.** The
gate's row for it is gone, and no figure for it is kept current. It happens to fit today, at 614 pt
against 620, and nothing will notice when it stops.

**Second: the window's minimum is the height its content fits.** `WindowMetrics.deviceListFloor`
goes from one row (46 pt) to the table's own floor, **104**, capped at the list's own height. The
declaration is now what the content needs, not a request the table ignores:

| state — `ui-probe`, 2026-09-24, Xcode 27.0 / macOS 27.0 | 1 drive | 2–6 drives | window, 6 drives |
|---|---|---|---|
| idle, running, paused, finished, stop-on-error, no selection | 556 | 568 | 600 |
| `starting` | 570 | 582 | **614** |

Heights are content in points; the window adds the 32 pt title bar. Declared and measured are the
same number in all fourteen rows `window-fit-check.sh` checks. Until this amendment the declaration
was 510 pt (524 starting) in every row, 46–57 pt below the measurement. The worst case is `starting`
with six drives, **614 pt**. That is one more than the 613 recorded since 2026-08-22, because 104 is
the real window's figure and the probe reads the table at 103. It clears 1280x800 by **86 pt** and
1440x900 by 186. With one drive nothing moves. With two or more, the window can no longer be dragged
below 600 pt.

**`window-fit-check.sh` gains a third check, and it fails the gate rather than warning**: a state
whose declared minimum is below the height its content fits. Until now the gate read only the larger
of the two numbers. That is the right number to hold against a budget and the wrong one to stop at,
and the gate passed through the whole band. On 2026-09-24 a mutation put the floor back to 46. The
new check failed all fourteen rows, and it was the only check that caught it: the budget verdict
still read *fits*.

**Function first at the floor (user, 2026-09-24).** *"It is acceptable to have minor cosmetic
imperfections at the floor vertical size. The priority is function, not aesthetics."* A finding at
the bottom of the window's range is therefore classed before anyone chases it:

- **functional** when something a user needs becomes unreachable, such as a control off screen or
  text a user must read that no scrolling reaches;
- **cosmetic** otherwise.

It is recorded here because it decides what the next walk of such an item accepts.

**Given up, knowingly, and cosmetic.** The first layout happens before any drive is listed. It sees
the empty-state placeholder, which keeps the 104 pt floor. So with one drive attached, a window
restored below 600 pt opens up to 12 pt taller than it needs, and nothing shrinks it back.

**Not yet shown on hardware.** *(Shown 2026-09-25 — below.)* Every figure above is the probe's. The shipped window has read 1–2 pt
taller than the probe. During a run, its floor has read 15 pt above the probe's `running` figure
and 1 pt above `starting`'s (Step 11 chunk 9, 2026-09-22, and again on 2026-09-23). The probe does
not explain that. Step 11 chunk 11 item 6's re-walk confirms that the sheet sits inside the window
again.

*(2026-09-25: **shown on hardware**, on the build installed 2026-09-24 18:01:53. Step 11's re-walk of
chunk 11's item 6 and chunk 9's items 2, 3 and 6 read the window stopping at **600 pt** with six
drives and with two and at **588** with one, pushed to **614** at Start, and holding **615** while a
run was on: 15 pt above the probe's `running` window again, and 1 above `starting`'s. So the shipped
window's worst case is 615, and it clears 1280x800 by **85 pt**, not 86. The sheet sat 24 pt inside
the window at every size taken. The 615 is recorded beside the probe's 614, not adopted: the gate's
figure is still 614.)* *(Adopted later the same day, by user decision: the amendment above.)*

### 2026-08-20 — NFR-USE-9 corrected: the instrument was wrong, and the budget with it

**The gate was answering "does it fit" with a height at which it demonstrably does not.**
`window-fit-check.sh` read `NSWindow.contentMinSize` — what SwiftUI *declares* — and that number is
built from the `.frame(minHeight:)` each pane asks for. `WindowMetrics.deviceListFloor` asks the
drive list for **46 pt**, one row, and **the AppKit table backing that pane will not lay out below
about 104 whatever it is told**. SwiftUI believed the 46, so the declared total described a height
the content cannot occupy, and it was short by **58 pt** in every state.

Found by driving the shipped window with accessibility scripting: the real app clamps at **575 pt**
where the gate reported 517. Confirmed two further ways — a render at the declared minimum clips its
header, and raising `deviceListFloor` to 104 moves the declared number to 543 exactly, which is what
the app enforces.

> *2026-09-24: on the Xcode 27 / macOS 27 build the shipped window does not clamp at the table. It
> drags down to the declared number, and the content is cut off in the gap between the two. The
> amendment of that date, above, raises `deviceListFloor` to 104 for that reason.*

**The gate now measures the layout instead of the declaration.** `--limits` reports the larger of
the declared minimum and the smallest height at which the laid-out content stops overflowing the
space it is given. Each can be too small — a declared floor a control ignores, or a view whose whole
body is a scroll region and so never overflows — and neither can be too large. This is why the
requirement above now constrains *how* the minimum is measured and not only that it is derived.

**Two consequences, and the second is the reason this amendment exists.**

First, the run controls' duplicate refusals were finally collapsed — the fix the 2026-08-19
amendment described as worth ~80 pt and deferred. It was worth exactly that: `starting` went from
718 to **638**. In the four transient states (`starting`, `pausing`, `stopping`, `finishing`) the
run state is itself the reason every control refuses, and the status line already names it, so one
sentence draws where three did. Each sentence measures 40 pt.

Second, **the committed budget moves from 620 to 700** (user decision, 2026-08-20) — a 13.3-inch at
**1280x800** with the Dock showing, rather than at every scaling it offers.

That is not a retreat from a met commitment. The 620 target was chosen on 2026-08-19 *from the
broken numbers*, which showed every state but one fitting it. None of them did: corrected, `running`
and `paused` miss 620 by 4 pt with six drives attached, and `starting` missed it by 98. 700 is where
the decision started before the wrong figures made a tighter target look free, and against it every
state fits with at least **62 pt to spare** — with `scripts/.window-fit-exceptions` empty for the
first time since it was created. *(2026-09-24: **86 pt** since that day, against 614. It was 87
from 2026-08-22, when `starting` went from 638 to 613, as the next amendment records. 62 is left as
the figure of 2026-08-20.)* *(2026-09-25: **85 pt**, against the shipped window's 615, the worst
case of record since that day by user decision.)*

**Amended 2026-08-24 — 1152x720 now fits outright.** This paragraph used to end: *"A user at
1152x720 gets a window that fits at rest and grows behind the Dock for the few seconds a run spends
starting."* That was true when written. Deleting the refusal lines under the run buttons on
2026-08-22 took the worst case (`starting`, six drives) from 638 pt to **613 pt**, and 1152x720
allows 620 — so every state now fits **every** 13.3-inch scaling this machine offers, `starting`
included, with 7 pt to spare at the tightest. The stated non-goal has nothing left to state.

⚠️ **Measured on the shipped window for the first time on 2026-09-22, and the margin is 5 pt, not
7.** Step 11's chunk 9 re-walk found the real window pushed to **615 pt** at Start where the gate
models 613 — so 1152x720 still fits outright, by five points. Every figure in this section comes from
`window-fit-check.sh`, which measures an `NSHostingView` in a probe window; that model is now known
to be accurate to 2 pt, and to be 2 pt optimistic. The gate is unchanged.

> ⚠️ **2026-09-24: 1152x720 is not maintained any more**, so neither paragraph above is a current
> claim. The amendment of that date (above) retires the target, and `window-fit-check.sh` no longer
> checks that scaling. The worst case is **614 pt** since `deviceListFloor` went to 104, not 613
> *(615 since 2026-09-25, the shipped window's)*. That still fits 620, but nothing checks it. Both paragraphs are kept as they were written.

**The drive-count dependency is back, and it is small.** Increment 7 recorded the window's minimum
as independent of how many drives are attached. That was an artefact of the declared number, which
ignored drive count too. Measured honestly it swings **11 pt** between one drive and six, because
the list's real floor tracks its content where its declared floor does not. The gate checks both
ends, so the worst case is the one reported. *(2026-09-24: the swing is **12 pt** now, 556 against
568, since `deviceListFloor` went to 104. The declared floor tracks the drive count too, through
its cap at the list's own height.)*

### 2026-08-19 — NFR-USE-9 added: the main window has to fit the smallest supported Mac

**Why this is a new requirement rather than a bug fix.** The window opened at screen height and its
minimum did not fit a 13.3-inch Mac, and when that was investigated it turned out **nothing in
either requirements document said what it had to fit**. There was no requirement to be in breach
of. Step 11 increment 7 was built against a user decision, and a commitment with no requirement
behind it is one nobody can check later — so the decision is written down here.

**The correction the decision turned on: points, not pixels.** A 13.3-inch Apple Silicon Mac has a
2560x1600 **pixel** panel, and the first framing of this question used 1600 as the vertical budget.
macOS lays windows out in **points**, and that machine is **1440x900 points** at its default
scaling. Reasoning from the pixel number makes every figure look comfortable by a factor of 1.8,
and would have closed this question with the window still not fitting.

Measured on the development Mac rather than recalled: the title bar costs **32 pt**, the menu bar
takes **30 pt** out of `NSScreen.visibleFrame`, and a bottom Dock at the default tile size takes
roughly **70** more. So:

| scaling offered by a 13.3-inch Mac | points tall | budget for a window |
|---|---|---|
| 1440x900 (default) | 900 | 800 |
| 1280x800 | 800 | 700 |
| 1152x720 | 720 | 620 |

**What the requirement asks for beyond fitting.** That the minimum be *derived*. The number this
replaced was a literal in `ContentView` that expired **three times**, silently each time, because
nothing recomputes a literal and nothing was watching. The requirement therefore constrains how the
answer is arrived at and not only what it is — which is unusual for an NFR and is deliberate.
`scripts/window-fit-check.sh` is the check: it asks the real view hierarchy, through
`ui-probe --limits`, for the limits it hands a window.

**Known and recorded as not yet met.** The `starting` state needs a 631 pt window against the 620 pt
budget of the tightest scaling — over by **41 pt**. Every other state fits every scaling.

> **Superseded 2026-08-20, and every figure in the paragraph above is wrong.** The gate producing
> them was reading a declared minimum that was 58 pt short in every state; `starting` really needed
> 718. The scaling this amendment committed to was never met by any state. See the amendment
> below.

---

### 2026-08-27 — NFR-INST-1 gains a launch-time surface (no wording change)

**Not an amendment to the requirement.** NFR-INST-1's text is unchanged: the GUI shall report
registration status clearly, *including guiding the user when approval is required*. Recorded here
because **where** it discharges that obligation changed, and because the change is what lets Step 11
increment 10 delete the readiness banner without leaving a branch homeless.

**What was there before.** Registration status was reported in exactly one place — the
**Privileged Helper & Diagnostics** window, behind ⇧⌘D. That satisfied the requirement's letter and
had a gap the requirement did not anticipate: a user whose helper is not installed, not approved, or
answering a different protocol version could open the app, select a drive, press Start, and only
then meet a failure — and the *readiness banner* that reported some of it did so per-device, from a
call that conflates five conditions.

**What is there now.** A modal raised at launch, from `HelperAvailability` — a pure enum plus a pure
diagnosis over `SMAppService.status` and NFR-MAINT-1's version handshake *(and, since Step 16's
chunk 5c, 2026-10-12, whether the daemon's plist is in the app bundle)*. Six states, five of which
raise it:

| Condition | Offers |
|---|---|
| plist missing from the bundle | Quit |
| daemon never installed | Register Helper · Quit |
| installed, awaiting approval | Open Login Items… · Quit |
| enabled, handshake failed | Retry · Quit |
| enabled, protocol version differs | Register Helper · Quit |
| enabled, versions agree | *nothing — no modal* |

**Remedy-first, not Quit-only** (user decision 2026-08-26). The first proposal was a fatal modal
offering only Quit; it was rejected on evidence, because this app already contains a Register button
and already calls `SMAppService.openSystemSettingsLoginItems()`. A Quit-only modal produces
*quit → relaunch → still not registered → same modal → quit*, with the dialog's own text naming a
window the dialog prevents reaching. **A missing plist is the only genuinely Quit-only state** — that
is a broken installation and nothing in-app repairs it.

**Why the diagnosis is app-wide rather than from a failed per-device call.** `SMAppService.status` is
a local query needing no daemon, and the handshake is NFR-MAINT-1's. Together they separate all five
conditions. *(2026-10-12: not on a Mac that has never registered the daemon. There `SMAppService.status`
is `.notFound` with the plist present, as it is for a missing plist (`CONSTRAINTS.md` §1), so the gate
offered only Quit to a first install — `PROGRESS.md`, *Finding, 2026-10-12*. Since Step 16's chunk 5c,
the same day, the diagnosis also reads whether the plist is in the bundle, which separates them.)* The per-device readiness call separates none: its error handler catches *any* XPC
transport error, including the transient blip while the daemon restarts on every helper reinstall — so
a fatal modal fired on that would go off during routine maintenance.

**What this costs, accepted knowingly** (user decision 2026-08-26). Enumeration, capacity, serial and
USB link speed are all app-side IOKit reads that work with no helper at all. A launch-time gate means
a user with a broken helper cannot reach them. That trade was put to the user and taken.

**The gate fires once, at launch, and never again** — not on activation, not on a timer.
`checkProtocolVersion` travels on the *owning* XPC connection, which is blocked for the whole of a
run (the D1 measurement of 2026-08-04), so a re-check able to fire mid-run would queue behind the
call it interrupted. One consequence is load-bearing elsewhere: no run can be in flight while the
gate is up.


### 2026-09-02 — NFR-INST-4 rehomed: the Full Disk Access check moves to the start of a run

**No wording change.** The requirement's three clauses — detect the permission, report its absence
**before a run is attempted rather than as a run failure**, and guide the user to System Settings —
are all still discharged. What changed is *where*, and the move makes the middle clause true in a
way it was not before.

**Where it was.** In the Selected device pane, as one branch of a readiness banner driven by the
helper's `blockingCause`, refreshed on selection change and on mount change only.

**Why that was not good enough, and it is a distinction worth keeping.** *"Report it before a run"*
and *"report it at selection"* are not the same requirement, and the weaker one had been passing for
the stronger. The pane's answer was a **snapshot with no expiry**: grant the permission with the app
open and nothing invalidated it, so the pane went on asserting the opposite indefinitely. It looked
like the earliest possible report and was in fact a stale one.

> A check placed where the condition *matters* is fresh by construction. A check placed early is
> only fresh if something invalidates it — and nothing did.

**Where it is now.** An injected step of `DevicePreparation`, **before the unmount**, raising a
two-button modal — *Open Full Disk Access Settings…* and *Cancel Test* — and abandoning the start
with nothing unmounted and nothing claimed.

**The ordering is part of the requirement being met, not an implementation detail.** After the
unmount, a denied grant would take a multi-volume drive down, show a dialog offering only Cancel,
and remount everything for nothing — changing the user's machine to learn something knowable before
anything was touched.

**Two buttons rather than one** (user decision 2026-08-26). A message naming the Settings path
satisfies the third clause on its own, so one button would not have breached the requirement; it
would have deleted a working one-click remedy and contradicted the remedy-first shape chosen for the
launch gate.

**Only a *denied* probe stops a run.** `FullDiskAccessState` has three states because the probe can
be conclusive in only two directions, and `needsFullDiskAccess` is true for `denied` alone. An
`.unknown` probe and an unreachable helper both carry on to the unmount, and the acquire's own
helper-side precondition refuses if it must — the guard that has always decided this. Refusing to
start on an inconclusive answer would send a user to a Settings pane that was never the problem.

**What it gained by moving.** In view code the check had **zero** automated cover — any mutation to
it survived the whole suite. It now sits in a type whose every operation is injected, and 9 new tests
plus the 60 existing preparation and controller tests reach it. The dialog itself remains
human-only: an `.alert` cannot be rendered by this project's harness.

**What was deleted with it.** The rest of the readiness banner — the *volumes mounted* branch (false
since Start took ownership of the unmount), *ready*, *checking…* and *already held* — along with
`refreshReadiness()` and its three triggers. `DeviceListView` no longer holds an XPC connection at
all. `DeviceReadiness` and `checkDeviceReadiness` are unchanged and still carry this answer; only
their consumer moved.

---

### 2026-10-12 — NFR-COMPAT-2: the target stays macOS 26.0, and further testing is on macOS 27 (no wording change)

**User decisions, 2026-10-12**, after Step 16's clean-Mac walk ran on macOS 27.0.1: *"We will
perform all further testing on MacOS 27. Where relevant, this should be noted so MacOS 26
compatibility is never assumed, especially for the Quick Start Guide."* Later the same day, on the
plan for the walk's finding: *"Keep 26.0. The documentation should not claim testing exclusive to
26.0 or 27.0. Unless we know for sure, we should acknowledge that the testing could have been on
either OS."*

NFR-COMPAT-2's wording is not changed. The build targets macOS 26.0 —
`MACOSX_DEPLOYMENT_TARGET`, `LSMinimumSystemVersion` and the `LC_BUILD_VERSION` minos are all 26.0 —
and the user kept it there. Testing has run on both versions: this Mac ran macOS 26 until
2026-09-16 and macOS 27 since, and the clean Mac Step 16 walked runs 27.0.1. No run of a build made
since 2026-09-16 is recorded on macOS 26, and none is planned, so **compatibility with macOS 26 is
not assumed** for today's build; where a record does not settle which version a test ran on, it
could have been either. `README.md`'s *Requirements* says so, and `Quick_Start_Guide.md` is to say
so when chunk 6 writes it (`BUILD-PLAN.md`, Step 16's detailed step 11).

*What would move it:* a test run on macOS 26, or a change to the deployment target.

*(Corrected later on 2026-10-12, by the user's rule above. Until then this amendment's title said
"macOS 27 is the only version tested"; its body, that NFR-COMPAT-2 "is met as a build setting and
not as a tested fact, and nothing in this project claims the app works on macOS 26", that
`README.md`'s *Requirements* "names macOS 27", and that whether the target moves was "put to them
2026-10-12 with the fix".)*

---


## Assumptions

- This is a **single-user, single-host desktop tool**; multi-user concurrency, networked operation, and high-availability/service-uptime requirements are not applicable.
- The product is **English-only**; no localization infrastructure (string catalogs, translation) is built for the first release (decision 2026-06-25).
- "Performance" targets are about overhead and responsiveness, not absolute throughput — absolute speed is bounded by the device and USB link, which the tool measures rather than controls.

## Out of Scope (Non-Functional)

- **SMART/NVMe-derived health metrics** as a quality signal — excluded with the functional feature (USB-to-SATA SAT pass-through unreliability). — *ADR Telemetry sub-decision*
- **Throughput-optimizing pipelined I/O** — the first release accepts serialized-I/O runtimes; pipelining is a later optimization. — *ADR Trade-off Analysis*
- **Localization / internationalization** — English-only for v1; no translation infrastructure. — *user decision 2026-06-25*
- **Screen-reader (VoiceOver) support** — the GUI is not required to work with a screen reader, and no VoiceOver behaviour is verified. The rest of NFR-USE-8 (never pass/fail by colour alone, Dynamic Type, contrast) is unaffected. — *user decision 2026-08-11; see Amendments*

## Open Questions (to resolve during iteration)

1. ~~**Performance overhead target (NFR-PERF-3):**~~ **Resolved 2026-06-25** — qualitative "device-bound, not host-bound"; no fixed percentage.
2. ~~**Metrics refresh cadence (NFR-PERF-5)** and **ETA accuracy tolerance (NFR-PERF-6):**~~ **Resolved 2026-06-25** — refresh at least once per second; ETA qualitative (measured-throughput-derived, converges over time).
3. ~~**Code-signature validation strictness (NFR-SEC-2):**~~ **Resolved 2026-06-25** — Team-ID match only (bundle identifier / Apple anchor not separately pinned). *(2026-11-02: the code pins the Apple anchor with the Team ID, and NFR-SEC-2's text now says so.)*
4. ~~**Accessibility commitment (NFR-USE-8):**~~ **Resolved 2026-06-25** — Should / best-effort; not a v1 release gate.
5. ~~**Localization:**~~ **Resolved 2026-06-25** — English-only for v1; no localization infrastructure (now in Out of Scope).
6. ~~**Logging verbosity/retention (NFR-OBS):**~~ **Resolved 2026-06-25** — `os_log` events as specified in NFR-OBS-1/2 are sufficient; no user-visible activity log or formal level/retention rules for v1.
   *(2026-09-30: still resolved. The one-to-three-day window under NFR-OBS-2 is a measured fact
   about macOS, not a retention rule this product sets.)*
7. ~~**Minimum deployment target:**~~ **Resolved 2026-06-25** — minimum deployment target is macOS 26 (Tahoe); Xcode/Swift versions are not pinned in the spec (left to build config).
   *(2026-10-12: still the target, kept by the user's decision that day — the amendment of that
   date. Until the user's later rule the same day this note said "and tested on macOS 27 only".)*
