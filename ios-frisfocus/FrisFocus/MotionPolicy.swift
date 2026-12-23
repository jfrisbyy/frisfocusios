//
//  MotionPolicy.swift
//  FrisFocus
//
//  Reduce Motion, decided in one place. With the system setting on, large
//  motion (slides, scales, pushes, endless pulses and drifts) becomes a
//  static state or a short cross-fade. Every `.transition` in the app goes
//  through `motionTransition`, so a new screen cannot forget.
//

import SwiftUI

enum MotionPolicy {
    /// How long a cross-fade stands in for a movement.
    static let crossFadeDuration: Double = 0.2

    /// The transition to use: the designed one normally, a plain fade when
    /// Reduce Motion is on.
    static func transition(_ designed: AnyTransition, reduceMotion: Bool) -> AnyTransition {
        transitionStyle(reduceMotion: reduceMotion) == .crossFade ? .opacity : designed
    }

    enum TransitionStyle { case designed, crossFade }

    /// The decision behind `transition`, readable without inspecting a transition.
    static func transitionStyle(reduceMotion: Bool) -> TransitionStyle {
        reduceMotion ? .crossFade : .designed
    }

    /// A one-shot animation: unchanged normally; with Reduce Motion, a short
    /// ease (a cross-fade for what is fading) in place of any spring or slide.
    /// `nil` stays `nil`.
    static func animation(_ designed: Animation?, reduceMotion: Bool) -> Animation? {
        guard reduceMotion, designed != nil else { return designed }
        return .easeInOut(duration: crossFadeDuration)
    }

    /// An endless animation (pulse, drift, sway, twinkle). With Reduce Motion
    /// it does not run at all: the element rests in its static state.
    static func repeating(_ designed: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : designed
    }

    /// Whether ambient loops (sun breathing, rays, clouds, stars, golden
    /// pulse, typing dots) should run.
    static func runsAmbientLoops(reduceMotion: Bool) -> Bool { !reduceMotion }

    /// Whether the sun and sky glide to a new position (true) or snap (false).
    static func glidesSunAndSky(reduceMotion: Bool) -> Bool { !reduceMotion }

    /// Whether a share overlay or card may scale/slide in (true) or just fade (false).
    static func movesShareOverlays(reduceMotion: Bool) -> Bool { !reduceMotion }
}

private struct MotionTransitionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let designed: AnyTransition

    func body(content: Content) -> some View {
        content.transition(MotionPolicy.transition(designed, reduceMotion: reduceMotion))
    }
}

private struct MotionRepeatingModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let designed: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(MotionPolicy.repeating(designed, reduceMotion: reduceMotion), value: value)
    }
}

private struct ReduceMotionTransactionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transaction { t in
            // Every withAnimation under here (springs, slides) settles as a
            // short cross-fade instead when Reduce Motion is on.
            t.animation = MotionPolicy.animation(t.animation, reduceMotion: reduceMotion)
        }
    }
}

extension View {
    /// App-wide: with Reduce Motion on, any animated change becomes a short
    /// cross-fade. Applied once at the root.
    func reduceMotionCrossFade() -> some View {
        modifier(ReduceMotionTransactionModifier())
    }

    /// `.transition` that becomes a plain fade under Reduce Motion.
    func motionTransition(_ designed: AnyTransition) -> some View {
        modifier(MotionTransitionModifier(designed: designed))
    }

    /// An endless `.animation(_, value:)` that does not run under Reduce Motion.
    func motionRepeating<V: Equatable>(_ designed: Animation, value: V) -> some View {
        modifier(MotionRepeatingModifier(designed: designed, value: value))
    }
}
