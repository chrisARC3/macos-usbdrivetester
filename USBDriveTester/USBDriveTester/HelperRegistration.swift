//
//  HelperRegistration.swift
//  USBDriveTester (app target — unprivileged)
//
//  Owns the `SMAppService` lifecycle of the privileged LaunchDaemon (FR-ARCH-3,
//  NFR-SEC-5) and reports its status clearly, including guiding the user through the
//  System Settings approval when one is required (NFR-INST-1).
//
//  Registering a daemon does NOT elevate this process. The app stays unprivileged
//  for its whole life (FR-ARCH-2, NFR-SEC-1); it asks launchd to install a daemon,
//  and the user authorises that in System Settings. Nothing here runs as root.
//
//  Both ends of the lifecycle live here: `register()` (Step 3, FR-ARCH-3) and
//  `uninstall(using:runIsActive:)` (Step 4, NFR-INST-3) — installation and removal
//  are two halves of one problem and drift apart when kept in separate places.
//

import AppKit
import Foundation
import Observation
import ServiceManagement
import os

private let log = Logger(subsystem: HelperIdentity.loggingSubsystem, category: "lifecycle")

@MainActor
@Observable
final class HelperRegistration {

    /// The daemon as `SMAppService` sees it. The plist name must match the file in
    /// `Contents/Library/LaunchDaemons/` exactly, which is why the name is derived from
    /// ``HelperIdentity`` rather than written out here: a mismatch reads `.notFound`.
    ///
    /// **So does a daemon that has never been registered on this Mac**, with its plist exactly
    /// where it belongs — CONSTRAINTS.md §1, measured 2026-10-12 on Step 16's clean-Mac walk.
    /// Until that day this comment called a mismatch *"the single most common cause of a
    /// permanent `.notFound`"*; on a first install the commonest cause is not having registered
    /// yet. Telling the two apart is ``daemonPlistIsEmbedded``'s job.
    private let service = SMAppService.daemon(plistName: HelperIdentity.daemonPlistName)

    /// Last status read from the system. Refreshed explicitly, never cached across
    /// an action — `SMAppService.status` is a live query.
    private(set) var status: SMAppService.Status

    /// Human-readable result of the last action taken, shown verbatim in the UI.
    private(set) var lastActionMessage: String = "No action taken yet."

    /// True while an async action is in flight, so the UI can disable its controls.
    private(set) var isBusy = false

    init() {
        let initialStatus = service.status
        status = initialStatus
        // Bound to locals rather than read through `self`: the Logger interpolation
        // is an autoclosure, so touching `self.service` here would capture self.
        let statusName = Self.name(for: initialStatus)
        // The second witness, beside the status because `.notFound` means nothing without it
        // (Step 16 chunk 5c): a person reading this one line can tell a first install from a
        // broken bundle without opening the bundle.
        let plistInBundle = daemonPlistIsEmbedded ? "yes" : "no"
        log.notice("""
                   registration manager initialised; daemon \
                   \(HelperIdentity.daemonPlistName, privacy: .public) status \
                   \(statusName, privacy: .public); plist in bundle \
                   \(plistInBundle, privacy: .public)
                   """)
    }

    // MARK: - Actions

    /// Re-read the daemon's status from the system.
    func refresh() {
        let previous = status
        status = service.status
        if previous != status {
            log.notice("""
                       daemon status changed \(Self.name(for: previous), privacy: .public) -> \
                       \(Self.name(for: self.status), privacy: .public)
                       """)
        }
    }

    /// Install the daemon (FR-ARCH-3).
    ///
    /// ## Why a thrown error is not necessarily a failure
    ///
    /// On a first registration `SMAppService.register()` throws
    /// `SMAppServiceErrorDomain` code 1 — "Operation not permitted" — *even though the
    /// daemon is successfully submitted*, because it cannot be enabled until the user
    /// approves it. The status transitions `notFound -> requiresApproval` regardless.
    /// Observed on macOS 26 on 2026-07-27.
    ///
    /// Reporting that verbatim would tell the user registration failed at precisely
    /// the moment they need to be sent to System Settings to approve it — the opposite
    /// of the guidance NFR-INST-1 requires. So the *resulting status* is the source of
    /// truth for the message, and the thrown error is only surfaced when the status
    /// agrees that something actually went wrong.
    func register() {
        log.notice("register() requested for \(HelperIdentity.daemonPlistName, privacy: .public)")

        var thrown: NSError?
        do {
            try service.register()
        } catch {
            thrown = error as NSError
        }
        refresh()

        switch (thrown, status) {
        case (_, .requiresApproval):
            lastActionMessage = """
                                The helper was installed and now needs your approval. Choose \
                                "Open Login Items…", enable this app under "Allow in the \
                                Background", then choose Refresh.
                                """
            log.notice("register() submitted; awaiting user approval")

        case (nil, _):
            lastActionMessage = "Registration submitted."
            log.notice("register() succeeded")

        case (let error?, _):
            lastActionMessage = """
                                Registration failed: \(error.localizedDescription) \
                                [\(error.domain) \(error.code)]
                                """
            log.error("""
                      register() failed: \(error.domain, privacy: .public) \
                      \(error.code, privacy: .public) — \
                      \(error.localizedDescription, privacy: .public)
                      """)
        }
    }

    /// Fully remove the privileged helper (NFR-INST-3, NFR-SEC-5).
    ///
    /// The sequence, in this order for a reason:
    ///
    ///   1. **App-side guard.** If a run is active, refuse immediately — no XPC round
    ///      trip is needed to know the answer.
    ///   2. **Ask the helper.** It is the authority on whether it holds a device, and
    ///      this is what makes it release one (NFR-REL-5). Failure here means
    ///      *unknown*, not unsafe — see ``UninstallPrecondition``.
    ///   3. **Drain the connection** before removing the daemon it points at, so the
    ///      app is not left holding a connection to a service that no longer exists.
    ///   4. **Unregister, then poll** — see ``performUnregister(warning:)``.
    ///
    /// - Parameters:
    ///   - connection: The live XPC connection, needed for steps 2 and 3.
    ///   - runIsActive: The app's view of run state. Simulated in Step 4; driven by
    ///     the run-control state machine from Step 11.
    /// - Parameter completion: run when the attempt has settled, with whether the daemon was
    ///   actually removed. Optional and defaulted, so the diagnostics panel — which has nothing to
    ///   do afterwards — is unchanged. The launch gate uses it to **register again straight after**,
    ///   which is the only way to replace a running daemon; see `AppModel.performHelperGateAction`.
    ///   It is called on every exit from this method, refusals included, so a caller can never be
    ///   left waiting on a callback that silently never comes.
    func uninstall(using connection: HelperConnection,
                   runIsActive: Bool,
                   completion: (@MainActor (Bool) -> Void)? = nil) {
        log.notice("uninstall requested (runIsActive=\(runIsActive, privacy: .public))")

        // 1. Cheap, local refusal first.
        if runIsActive, case .refuse(let reason) = UninstallPrecondition.evaluate(runIsActive: true) {
            lastActionMessage = reason
            log.notice("uninstall refused: a run is active")
            completion?(false)
            return
        }

        isBusy = true

        // 2. The helper decides whether it is safe.
        connection.prepareForShutdown { [weak self] readiness in
            guard let self else { return }

            switch UninstallPrecondition.evaluate(runIsActive: runIsActive,
                                                  helperReadiness: readiness) {
            case .refuse(let reason):
                self.lastActionMessage = reason
                self.isBusy = false
                log.notice("uninstall refused by the helper: \(reason, privacy: .public)")
                completion?(false)

            case .proceed(let warning):
                if let warning {
                    log.notice("uninstall proceeding without confirmation: \(warning, privacy: .public)")
                } else {
                    log.notice("helper confirmed it is idle; proceeding with uninstall")
                }
                // 3. Drain before removing.
                connection.invalidate()
                // 4. Remove.
                self.performUnregister(warning: warning, completion: completion)
            }
        }
    }

    /// Unregister and then **poll** until the status actually settles.
    ///
    /// Two behaviours make polling necessary rather than tidy. `unregister()` is
    /// asynchronous inside the system, so the status lags the call returning
    /// (BUILD-PLAN Step 4, risks). And — as `register()` already demonstrated in
    /// Step 3 — `SMAppService` can report an error for an operation that nonetheless
    /// takes effect, so the settled status is more trustworthy than the thrown error.
    /// The error is therefore kept and reported only if removal genuinely did not
    /// happen.
    private func performUnregister(warning: String?,
                                   completion: (@MainActor (Bool) -> Void)? = nil) {
        Task {
            defer { isBusy = false }

            var thrown: NSError?
            do {
                try await service.unregister()
                log.notice("unregister() returned without error")
            } catch {
                thrown = error as NSError
                log.error("""
                          unregister() reported: \(thrown!.domain, privacy: .public) \
                          \(thrown!.code, privacy: .public) — \
                          \(thrown!.localizedDescription, privacy: .public) \
                          (polling status to see whether it took effect anyway)
                          """)
            }

            let removed = await pollUntilNotRegistered(timeout: 10)
            let prefix = warning.map { "\($0)\n\n" } ?? ""

            if removed {
                lastActionMessage = prefix + "The helper was removed. Status is now notRegistered."
                log.notice("uninstall complete; status notRegistered")
            } else if let thrown {
                lastActionMessage = prefix + """
                                    Removal failed: \(thrown.localizedDescription) \
                                    [\(thrown.domain) \(thrown.code)]. Status is \(statusName).
                                    """
                log.error("uninstall failed; status \(self.statusName, privacy: .public)")
            } else {
                lastActionMessage = prefix + """
                                    Removal was submitted but the status is still \(statusName) \
                                    after 10s. Choose Refresh in a moment.
                                    """
                log.error("""
                          uninstall did not settle within 10s; status \
                          \(self.statusName, privacy: .public)
                          """)
            }

            completion?(removed)
        }
    }

    /// Replace a daemon that is installed and running: remove it, then register again.
    ///
    /// **`register()` cannot replace a running daemon on its own** — measured at the keyboard on
    /// 2026-08-31 (chunk 13 item 7). On a service that is already `enabled` it reports success and
    /// reloads nothing, so the old process goes on serving the old protocol version. The gate's
    /// `versionMismatch` remedy, whose own message promises exactly this, was inert.
    ///
    /// - Parameter completion: run when the whole sequence has settled, so a caller can re-diagnose.
    ///   Called on refusal too, so nothing can be left waiting.
    func replaceRunningDaemon(using connection: HelperConnection,
                              runIsActive: Bool,
                              completion: (@MainActor () -> Void)? = nil) {
        uninstall(using: connection, runIsActive: runIsActive) { [weak self] removed in
            guard let self else { return }
            guard removed else {
                // `uninstall` has already put the reason in `lastActionMessage` and on the log.
                completion?()
                return
            }
            Task {
                await self.registerUntilAccepted(timeout: 15)
                completion?()
            }
        }
    }

    /// Register, retrying while the system is still refusing.
    ///
    /// **The status reaching `notRegistered` is not the same as the system being ready to accept a
    /// new registration.** Measured 2026-09-01: a `register()` issued the instant the removal
    /// settled was refused with `SMAppServiceErrorDomain 1 — Operation not permitted`, leaving the
    /// gate on `notRegistered` and needing a second press. The gate's whole design is one step
    /// forward per press, so one press has to finish the job.
    ///
    /// Polling rather than a fixed delay, for the reason ``performUnregister(warning:completion:)``
    /// already gives: these operations settle asynchronously inside the system and the settled
    /// status is more trustworthy than what the call returned. The attempt count is logged, because
    /// how long this actually takes is not documented anywhere and the log is where we will find out.
    private func registerUntilAccepted(timeout: TimeInterval) async {
        let deadline = Date().addingTimeInterval(timeout)
        var attempts = 0

        while Date() < deadline {
            attempts += 1
            register()
            if status != .notRegistered {
                log.notice("""
                           register() accepted after \(attempts, privacy: .public) attempt(s); \
                           status \(self.statusName, privacy: .public)
                           """)
                return
            }
            try? await Task.sleep(for: .milliseconds(500))
        }

        log.error("""
                  register() still refused after \(Int(timeout), privacy: .public)s and \
                  \(attempts, privacy: .public) attempt(s); status \
                  \(self.statusName, privacy: .public)
                  """)
    }

    /// Poll `.status` until the daemon is gone or the timeout expires.
    /// - Returns: whether the status reached `.notRegistered`.
    private func pollUntilNotRegistered(timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            refresh()
            if status == .notRegistered { return true }
            try? await Task.sleep(for: .milliseconds(250))
        }
        refresh()
        return status == .notRegistered
    }

    /// Open System Settings at Login Items & Extensions so the user can approve the
    /// daemon (NFR-INST-1). The daemon appears under the *app's* name there, which
    /// is what the plist's `AssociatedBundleIdentifiers` key buys us.
    func openLoginItemsSettings() {
        log.notice("opening System Settings > Login Items & Extensions for approval")
        SMAppService.openSystemSettingsLoginItems()
    }

    /// Open System Settings at Privacy & Security › Full Disk Access (NFR-INST-4).
    ///
    /// A different pane from the one above, and a different permission: Login Items
    /// approves the *daemon*, Full Disk Access is what lets it open a raw device at all.
    /// Both are required, neither implies the other, and being sent to the wrong one is a
    /// dead end — so they are separate actions rather than one "Open Settings" button.
    ///
    /// There is no `SMAppService`-style API for this pane, so it is a URL. It is a
    /// documented, long-standing one, but it is still a string that could stop working on
    /// a future macOS — hence the failure is logged rather than ignored, and the message
    /// the user sees always names the path in words as well.
    ///
    /// **It did stop working, in macOS 27.3** (release notes, 194595765): read on the user's Mac
    /// 2026-12-16, macOS 27.3 (26C62), it opens the top of Privacy & Security, with Full Disk
    /// Access listed and not selected, and `NSWorkspace.open` is not expected to report that as a
    /// failure, so the log line above cannot catch it. Kept, because it still lands one click away
    /// and on earlier releases it lands on the list itself; Apple publishes no replacement. The
    /// failure dialog says what to do from there: ``RunFailureRemedy/guidance``.
    static func openFullDiskAccessSettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        guard let url = URL(string: pane) else { return }
        if !NSWorkspace.shared.open(url) {
            log.error("""
                      could not open the Full Disk Access pane; the user must navigate to \
                      System Settings > Privacy & Security > Full Disk Access manually
                      """)
        }
    }

    // MARK: - Presentation

    /// Whether the user must approve the daemon in System Settings before it runs.
    var needsApproval: Bool { status == .requiresApproval }

    /// Whether the daemon is installed, approved, and expected to answer XPC.
    var isEnabled: Bool { status == .enabled }

    var statusName: String { Self.name(for: status) }

    /// What the current status means and what to do about it. Status alone is not
    /// actionable, and `.notFound` alone is not even a diagnosis: a Mac that has never
    /// registered the daemon reports it, and so does a bundle missing its plist.
    /// ``daemonPlistIsEmbedded`` tells them apart (Step 16 chunk 5c). Until 2026-10-12 this
    /// said `.notFound` was *"almost always a build-configuration mismatch"*.
    var statusExplanation: String {
        Self.explanation(for: status, plistIsEmbedded: daemonPlistIsEmbedded)
    }

    /// ``statusExplanation`` with its two inputs passed in, so that both `.notFound` branches can
    /// be tested without a Mac in either state.
    static func explanation(for status: SMAppService.Status, plistIsEmbedded: Bool) -> String {
        switch status {
        case .notRegistered:
            return "The daemon is not installed. Choose Register helper to install it."
        case .enabled:
            return "The daemon is installed and approved. It should answer XPC requests."
        case .requiresApproval:
            return """
                   The daemon is installed but is waiting for your approval. Open Login Items \
                   & Extensions and enable it under this app's name, then choose Refresh.
                   """
        case .notFound where plistIsEmbedded:
            return """
                   The daemon has not been registered on this Mac yet. macOS reports notFound \
                   until it has been registered once, and this app's bundle does contain its plist. \
                   Choose Register helper to install it; if that fails, check that the plist's \
                   Label matches its file name.
                   """
        case .notFound:
            // Unchanged from before chunk 5c, word for word: this is the branch the launch gate's
            // Quit-only message sends the user here to read, and it names the file.
            return """
                   The system cannot find the daemon's plist in this app bundle. Check that \
                   Contents/Library/LaunchDaemons/\(HelperIdentity.daemonPlistName) is embedded \
                   and that its Label matches the file name.
                   """
        @unknown default:
            return "Unrecognised status. Choose Refresh."
        }
    }

    /// Status conveyed by symbol as well as text — never colour alone (NFR-USE-8).
    var statusSymbolName: String {
        Self.symbolName(for: status, plistIsEmbedded: daemonPlistIsEmbedded)
    }

    /// ``statusSymbolName`` with its inputs passed in. A `.notFound` with the plist present takes
    /// `.notRegistered`'s symbol, because that is what it is.
    static func symbolName(for status: SMAppService.Status, plistIsEmbedded: Bool) -> String {
        switch status {
        case .enabled:          return "checkmark.circle.fill"
        case .requiresApproval: return "exclamationmark.triangle.fill"
        case .notRegistered:    return "circle.dashed"
        case .notFound:         return plistIsEmbedded ? "circle.dashed" : "xmark.octagon.fill"
        @unknown default:       return "questionmark.circle"
        }
    }

    // MARK: - The plist, as a second witness (Step 16 chunk 5c)

    /// Whether this app's bundle carries the daemon's plist, at the path `SMAppService` reads.
    ///
    /// **The second witness `.notFound` needs.** `SMAppService.status` reads `.notFound` until the
    /// daemon has been registered once on that Mac (CONSTRAINTS.md §1, measured 2026-10-12), and
    /// also when the plist is missing from the bundle, so the status alone cannot tell a first
    /// install from a broken one. This can. `AppModel.refreshHelperAvailability()` reads it beside
    /// the status for the launch gate, and ``statusExplanation`` and ``statusSymbolName`` read it
    /// for the diagnostics window.
    ///
    /// Computed rather than stored: it is one file-system check, and the bundle it checks is
    /// sealed by its signature.
    var daemonPlistIsEmbedded: Bool {
        Self.plistIsEmbedded(named: HelperIdentity.daemonPlistName,
                             inBundleAt: Bundle.main.bundleURL)
    }

    /// The check itself, with the name and the bundle passed in so a test can point it at a
    /// directory it built. `nonisolated` because it touches nothing but the file system, and so the
    /// test target can reach it without a main-actor hop.
    ///
    /// **Existence only.** A plist that is present but wrong — a `Label` that does not match — is
    /// not detected here; `register()` is what reports that, in its own error.
    nonisolated static func plistIsEmbedded(named name: String, inBundleAt bundleURL: URL) -> Bool {
        let plist = bundleURL
            .appendingPathComponent("Contents/Library/LaunchDaemons", isDirectory: true)
            .appendingPathComponent(name, isDirectory: false)
        return FileManager.default.fileExists(atPath: plist.path)
    }

    /// Where this app is running from.
    var bundlePath: String { Bundle.main.bundlePath }

    /// `SMAppService` records the *path* of the app that registered the daemon. A
    /// DerivedData path is rebuilt and replaced constantly, which strands the
    /// registration pointing at a binary that no longer exists — the classic
    /// symptom being a status that will not move off `.notFound` or
    /// `.requiresApproval` no matter how often you re-register. Running from
    /// /Applications keeps the path stable across rebuilds.
    var locationWarning: String? {
        guard !bundlePath.hasPrefix("/Applications/") else { return nil }
        return """
               Running from a temporary build location. SMAppService remembers the registering \
               app's path, so rebuilding can strand the registration here. Use \
               scripts/install-app.sh and run from /Applications for a stable test loop.
               """
    }

    private static func name(for status: SMAppService.Status) -> String {
        switch status {
        case .notRegistered:    return "notRegistered"
        case .enabled:          return "enabled"
        case .requiresApproval: return "requiresApproval"
        case .notFound:         return "notFound"
        @unknown default:       return "unknown(\(status.rawValue))"
        }
    }
}
