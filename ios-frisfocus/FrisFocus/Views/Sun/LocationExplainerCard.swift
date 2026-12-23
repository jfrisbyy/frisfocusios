//
//  LocationExplainerCard.swift
//  FrisFocus
//
//  The one line before the location prompt (VISION §4, startup
//  permissions). Nothing asks for location at launch; the first time the
//  sun is on screen without knowing where the person is, this says why it
//  would like to, and only "Use my location" shows the system dialog.
//  Until then — or if they say no — the sun keeps the 6:30 / 20:30 day.
//

import SwiftUI

struct LocationExplainerCard: View {
    let onAllow: () -> Void
    let onNotNow: () -> Void

    @Environment(\.sunSky) private var sky

    /// "Not now" is an answer too: the card doesn't come back.
    static let notNowKey = "location.explainer.notNow.v1"

    private var times: String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened)
        return "For now it rises at \(sky.sunrise.formatted(style)) and sets at \(sky.sunset.formatted(style))."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "sunrise.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.sunWarm)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your sun follows your real sunrise.")
                        .font(.sans(13.5, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(times)
                        .font(.sans(12, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityIdentifier("location.explainer.times")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button(action: onAllow) {
                    Text("Use my location")
                        .font(.sans(13, weight: .semibold))
                        .foregroundStyle(Theme.textCream)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Theme.textPrimary))
                }
                .buttonStyle(.plain)
                Button(action: onNotNow) {
                    Text("Not now")
                        .font(.sans(13, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.vertical, 8)
                        .minimumTapTarget(alignment: .leading)
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.paperCream))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.sunWarm.opacity(0.4), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("location.explainer")
    }
}
