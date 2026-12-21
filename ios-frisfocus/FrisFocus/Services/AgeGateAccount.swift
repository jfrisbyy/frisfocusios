//
//  AgeGateAccount.swift
//  FrisFocus
//
//  The age check's outcome, carried by the account as well as the
//  install (VISION §2.3). An account that already passed on another
//  phone skips the check when it signs in here; a pass on this phone is
//  written to the person's own profile so their next phone can skip it.
//
//  Only the outcome ever leaves the device: a boolean flag on the
//  profile row, written and read through two RPCs that act on the
//  caller's own row (the column is readable by no one else). The birth
//  date is never stored or sent anywhere.
//

import Foundation
import Supabase

extension AgeGate {
    /// What the age check decided.
    enum Outcome: Equatable {
        case passed, blocked
    }

    /// Decide an answer and keep only the outcome. The date is used for
    /// this one comparison and then dropped.
    @discardableResult
    static func submit(birthDate: Date, now: Date = Date()) -> Outcome {
        if age(from: birthDate, now: now) >= minimumAge {
            recordPass()
            DiagnosticsService.shared.record(.ageCheckPassed)
            return .passed
        } else {
            recordBlock()
            DiagnosticsService.shared.record(.ageCheckBlocked)
            return .blocked
        }
    }

    /// After a sign-in: does this person still need to answer? Not when
    /// this install already passed (the pass is pushed to the account),
    /// nor when the account records a pass from another phone (the pass
    /// is then remembered here too). A blocked install always asks.
    static func needsCheckAfterSignIn() async -> Bool {
        if isBlocked { return true }
        if hasPassed {
            await recordPassOnAccount()
            return false
        }
        if await accountHasPassed() == true {
            recordPass()
            return false
        }
        return true
    }

    /// The signed-in account's own flag; nil when it can't be read.
    static func accountHasPassed() async -> Bool? {
        do {
            let passed: Bool = try await supabase
                .rpc("my_age_check_passed")
                .execute()
                .value
            return passed
        } catch {
            Log.app.error("age check flag read failed: \(error)")
            return nil
        }
    }

    /// Write the pass to the signed-in person's own profile, when this
    /// install has passed. A no-op on the server until the profile row
    /// exists, so it is called again once the handle is claimed.
    static func recordPassOnAccount() async {
        guard hasPassed, !isBlocked else { return }
        do {
            try await supabase.rpc("record_age_check_passed").execute()
        } catch {
            Log.app.error("age check flag write failed: \(error)")
        }
    }
}
