//
//  CrashReporting.swift
//  FrisFocus
//
//  Crash reporting goes to Sentry, but only once a DSN exists. The start
//  decision lives here, behind a small protocol, so it can be tested and
//  so the app builds with or without the Sentry SDK linked:
//
//    - DSN empty  -> nothing starts, nothing is sent.
//    - DSN set    -> the reporter starts with that DSN and NO account
//                    identifiers (no user object, no default PII).
//
//  The real adapter (SentryReporter) is compiled only when the Sentry
//  package is part of the build.
//

import Foundation

/// Everything the app tells a crash reporter at start-up. Deliberately has
/// no user field: there is nothing here that could carry an identifier.
struct CrashReportingOptions: Equatable {
    var dsn: String
    var sendDefaultPII: Bool = false
    var attachUser: Bool = false
    var environment: String
}

protocol CrashReporting {
    func start(_ options: CrashReportingOptions)
}

enum CrashReportingConfig {
    /// DSN from the build (Info.plist `FRISFOCUS_SENTRY_DSN`, filled from a
    /// build setting of the same name), else the process environment.
    static func dsn(
        info: [String: Any]? = Bundle.main.infoDictionary,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String {
        let raw = (info?["FRISFOCUS_SENTRY_DSN"] as? String) ?? environment["FRISFOCUS_SENTRY_DSN"] ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // An unexpanded build variable means "not configured".
        return trimmed.hasPrefix("$(") ? "" : trimmed
    }

    /// Starts `reporter` only when `dsn` is non-empty. Returns whether it started.
    @discardableResult
    static func startIfConfigured(dsn: String, environment: String, reporter: CrashReporting) -> Bool {
        let trimmed = dsn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        reporter.start(CrashReportingOptions(dsn: trimmed, environment: environment))
        return true
    }

    /// App launch entry point.
    @discardableResult
    static func startAtLaunch() -> Bool {
        #if DEBUG
        let env = "debug"
        #else
        let env = "production"
        #endif
        return startIfConfigured(dsn: dsn(), environment: env, reporter: defaultReporter)
    }

    static var defaultReporter: CrashReporting {
        #if canImport(Sentry)
        return SentryReporter()
        #else
        return NoopReporter()
        #endif
    }
}

/// Used when the Sentry SDK is not linked into this build.
struct NoopReporter: CrashReporting {
    func start(_ options: CrashReportingOptions) {}
}

#if canImport(Sentry)
import Sentry

struct SentryReporter: CrashReporting {
    func start(_ options: CrashReportingOptions) {
        SentrySDK.start { o in
            o.dsn = options.dsn
            o.environment = options.environment
            o.sendDefaultPii = options.sendDefaultPII
        }
        SentrySDK.setUser(nil)
    }
}
#endif
