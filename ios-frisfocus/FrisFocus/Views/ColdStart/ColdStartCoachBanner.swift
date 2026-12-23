//
//  ColdStartCoachBanner.swift
//  FrisFocus
//
//  Screen 3's quiet coaching — shown only in the session right after the
//  cold-start board lands on home. Before the first check it nudges the
//  person to begin; the instant they check a task the sun rises (handled
//  by the live SunView) and this line celebrates it for a beat ("The
//  sun's rising."), then retires for good.
//

import SwiftUI

struct ColdStartCoachBanner: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if store.coldStartCoaching {
            let progress = store.coldStartProgress
            let started = progress.done > 0
            // Every setup page was skipped — there is no task to check,
            // so the coaching points at planting one instead. (A fresh
            // board with nothing pinned yet still has tasks to check.)
            let emptyBoard = progress.total == 0 && store.tasks.isEmpty

            Button {
                if emptyBoard {
                    dismiss()
                } else if progress.total > 0 && progress.done >= progress.total {
                    dismiss()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: emptyBoard ? "plus.circle.fill" : (started ? "sun.max.fill" : "hand.tap.fill"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(started && !emptyBoard ? Theme.sunOuter : Theme.textCream)
                        .symbolRenderingMode(.hierarchical)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(emptyBoard ? "Plant your first task" : (started ? "The sun's rising." : "Check your first task"))
                            .font(.sans(13.5, weight: .semibold))
                            .foregroundStyle(Theme.textCream)
                        Text(emptyBoard
                             ? "Your plan is empty — scroll to Today's plan and add one thing that matters."
                             : subtitle(started: started, progress: progress))
                            .font(.sans(11.5, weight: .regular))
                            .foregroundStyle(Theme.textCream.opacity(0.8))
                    }

                    Spacer(minLength: 0)

                    if started || emptyBoard {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Theme.textCream.opacity(0.7))
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(Color.white.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    Capsule(style: .continuous)
                        .fill(Theme.textPrimary.opacity(0.92))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Theme.sunWarm.opacity(started ? 0.5 : 0.0), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Theme.pageHorizontalPadding)
            .motionTransition(.move(edge: .top).combined(with: .opacity))
            .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.82), value: started)
            .accessibilityIdentifier("coldStartCoachBanner")
            .onChange(of: progress.done) { old, done in
                // The first check is what this coached: say so for a
                // beat, then retire for good. Retired on disk at once, so
                // a relaunch inside the beat doesn't bring it back.
                if old == 0 && done > 0 {
                    UserDefaults.standard.set(false, forKey: Store.coldStartCoachingKey)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { dismiss() }
                }
            }
        }
    }

    private func subtitle(started: Bool, progress: (done: Int, total: Int)) -> String {
        if !started {
            return progress.total == 0
                ? "Pin one from your season to today, then check it off."
                : "Watch the sun rise as your day fills."
        }
        if progress.total > 0 {
            return "\(progress.done) of \(progress.total) today · keep going"
        }
        return "keep going"
    }

    private func dismiss() {
        withAnimation(.easeOut(duration: 0.35)) {
            store.coldStartCoaching = false
        }
    }
}
