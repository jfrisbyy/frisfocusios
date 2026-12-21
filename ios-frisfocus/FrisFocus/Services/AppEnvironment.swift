//
//  AppEnvironment.swift
//  FrisFocus
//
//  The server addresses the app talks to. In a shipping build these are
//  the values Rork injects into `Config` at build time. In a DEBUG build
//  running under the test harness they point at the in-process stub
//  backend instead, so tests never reach a real server.
//

import Foundation

nonisolated enum AppEnv {
    static var supabaseURL: String {
        #if DEBUG
        if TestHarness.isActive { return StubBackend.supabaseURL }
        #endif
        return Config.EXPO_PUBLIC_SUPABASE_URL
    }

    static var supabaseAnonKey: String {
        #if DEBUG
        if TestHarness.isActive { return "stub-anon-key" }
        #endif
        return Config.EXPO_PUBLIC_SUPABASE_ANON_KEY
    }

    static var authURL: String {
        #if DEBUG
        if TestHarness.isActive { return StubBackend.authURL }
        #endif
        return Config.EXPO_PUBLIC_RORK_AUTH_URL
    }

    static var rorkAppKey: String {
        #if DEBUG
        if TestHarness.isActive { return "stub-app-key" }
        #endif
        return Config.EXPO_PUBLIC_RORK_APP_KEY
    }

    static var projectID: String {
        #if DEBUG
        if TestHarness.isActive { return "stub-project" }
        #endif
        return Config.EXPO_PUBLIC_PROJECT_ID
    }

    /// The session the Supabase client uses. Under the harness it routes
    /// every request through the stub backend.
    static var urlSession: URLSession {
        #if DEBUG
        if TestHarness.isActive { return TestHarness.stubSession }
        #endif
        return .shared
    }
}
