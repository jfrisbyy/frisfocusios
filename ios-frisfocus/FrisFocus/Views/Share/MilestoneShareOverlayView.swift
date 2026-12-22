//
//  MilestoneShareOverlayView.swift
//  FrisFocus
//
//  The milestone card's full-frame overlay — rendered live on the
//  viewfinder AND composited into the export by ShareCardRenderer, so
//  what you see is exactly what leaves the app.
//
//  Anatomy (bottom-left cluster, same warm share language as the day
//  card, instantly different at a glance):
//   1. Journey strip — tiny rounded thumbnails of the documented
//      process, toggleable
//   2. The flag mark (always present — it's this card's glyph) beside
//      a tracking-spaced MILESTONE eyebrow
//   3. The milestone title — big serif centerpiece, never toggleable
//   4. Progress ("3 OF 5 STEPS") or the LANDED stamp — toggleable.
//      Never points: a milestone card has no point value at all.
//   5. Season name — serif italic, toggleable
//   6. Timeline — "AIMED AT OCT 12 → LANDED OCT 9", toggleable
//   7. Attribution — orb glyph + "@USERNAME · FRISFOCUS". Mandatory on
//      anything leaving the app; absent on in-app shares.
//
//  `layer` mirrors the day overlay: the chrome and the flag mark render
//  as two separate transparent frames (identical layout) so the flag
//  can ride the signature rise over a clip's first ~1.2 s.
//

import SwiftUI

struct MilestoneShareOverlayView: View {
    let context: ShareMilestoneContext
    let options: MilestoneShareOptions
    let mode: ShareOverlayMode
    let username: String
    var layer: ShareOverlayLayer = .all
    var bottomPadding: CGFloat = 20

    private var markVisible: Bool { layer != .chrome }
    private var chromeVisible: Bool { layer != .sunOnly }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Landed extra — the same faint golden radial wash a full
            // day earns, anchoring the celebration.
            if context.isLanded {
                RadialGradient(
                    stops: [
                        .init(color: Color(hex: 0xFFC668).opacity(0.16), location: 0.0),
                        .init(color: Color(hex: 0xFFC668).opacity(0.05), location: 0.55),
                        .init(color: .clear, location: 1.0)
                    ],
                    center: UnitPoint(x: 0.28, y: 0.82),
                    startRadius: 0,
                    endRadius: 520
                )
                .opacity(chromeVisible ? 1 : 0)
                .allowsHitTesting(false)
            }

            // Soft bottom scrim under the text for legibility.
            VStack(spacing: 0) {
                Spacer()
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: Color.black.opacity(0.18), location: 0.55),
                        .init(color: Color.black.opacity(0.42), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 300)
            }
            .opacity(chromeVisible ? 1 : 0)
            .allowsHitTesting(false)

            cluster
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .allowsHitTesting(false)
    }

    // MARK: - Cluster

    /// Draws exactly `context.cardParts(...)`, top to bottom — the same
    /// list the tests read, so no part can sneak onto the card.
    private var cluster: some View {
        let parts = context.cardParts(options: options, mode: mode, username: username)
        return VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(clusterRows(parts).enumerated()), id: \.offset) { _, row in
                rowView(row)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.bottom, bottomPadding)
    }

    /// The flag mark and its eyebrow share a row; every other part is
    /// its own line.
    private func clusterRows(_ parts: [MilestoneCardPart]) -> [[MilestoneCardPart]] {
        var rows: [[MilestoneCardPart]] = []
        for part in parts {
            if part.kind == .eyebrow, let last = rows.last, last.first?.kind == .flag {
                rows[rows.count - 1].append(part)
            } else {
                rows.append([part])
            }
        }
        return rows
    }

    @ViewBuilder
    private func rowView(_ row: [MilestoneCardPart]) -> some View {
        if row.count > 1 {
            HStack(alignment: .center, spacing: 10) {
                ForEach(Array(row.enumerated()), id: \.offset) { _, part in
                    partView(part)
                }
            }
        } else if let part = row.first {
            partView(part)
        }
    }

    @ViewBuilder
    private func partView(_ part: MilestoneCardPart) -> some View {
        switch part {
        case .journeyStrip:
            // Journey strip — the documented process at a glance.
            journeyStrip
                .opacity(chromeVisible ? 1 : 0)

        case .flag(let landed):
            MilestoneFlagMarkView(isLanded: landed, diameter: 36)
                .opacity(markVisible ? 1 : 0)

        case .eyebrow(let text):
            Text(text)
                .font(.sans(10.5, weight: .semibold))
                .tracking(3.2)
                .foregroundStyle(Color(hex: 0xFFF6E6).opacity(0.7))
                .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                .opacity(chromeVisible ? 1 : 0)

        case .title(let text):
            // The title — the point of the card, never toggleable.
            Text(text)
                .font(.serif(28, weight: .medium))
                .foregroundStyle(Color(hex: 0xFFF6E6).opacity(0.97))
                .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 1)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(chromeVisible ? 1 : 0)

        case .progress(let text):
            Text(text)
                .font(.sans(11.5, weight: .semibold))
                .tracking(1.8)
                .foregroundStyle(Color(hex: 0xFFF6E6).opacity(0.85))
                .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                .opacity(chromeVisible ? 1 : 0)

        case .landedStamp(let text):
            landedStamp(text)
                .opacity(chromeVisible ? 1 : 0)

        case .seasonName(let text):
            // Season name — serif italic, family resemblance.
            Text(text)
                .font(.serifItalic(16, weight: .medium))
                .foregroundStyle(Color(hex: 0xFFF6E6).opacity(0.82))
                .shadow(color: .black.opacity(0.32), radius: 3, x: 0, y: 1)
                .lineLimit(2)
                .opacity(chromeVisible ? 1 : 0)

        case .timeline(let text):
            // Timeline — the journey in one quiet line.
            Text(text)
                .font(.sans(10, weight: .medium))
                .tracking(2.0)
                .foregroundStyle(Color(hex: 0xFFF6E6).opacity(0.6))
                .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                .opacity(chromeVisible ? 1 : 0)

        case .attribution(let text):
            // Attribution — identity, never a toggle.
            HStack(spacing: 7) {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0xFFE2A6), Color(hex: 0xF0A340)],
                            center: UnitPoint(x: 0.4, y: 0.35),
                            startRadius: 0,
                            endRadius: 6
                        )
                    )
                    .frame(width: 10, height: 10)
                    .shadow(color: Color(hex: 0xF0A340).opacity(0.7), radius: 3)

                Text(text)
                    .font(.sans(10.5, weight: .semibold))
                    .tracking(2.2)
                    .foregroundStyle(Color(hex: 0xFFF6E6).opacity(0.75))
                    .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
            }
            .padding(.top, 2)
            .opacity(chromeVisible ? 1 : 0)
        }
    }

    // MARK: - Pieces

    /// The proud landed mark — tracking-spaced gold text in a thin
    /// stamped capsule, tilted just a touch.
    private func landedStamp(_ text: String) -> some View {
        Text(text)
            .font(.sans(11, weight: .bold))
            .tracking(3.0)
            .foregroundStyle(Color(hex: 0xFFD98A))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .overlay(
                Capsule()
                    .strokeBorder(Color(hex: 0xFFD98A).opacity(0.75), lineWidth: 1.2)
            )
            .rotationEffect(.degrees(-2.5))
            .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
    }

    /// Tiny rounded thumbnails of the journey photos, oldest first.
    private var journeyStrip: some View {
        HStack(spacing: 6) {
            ForEach(context.journeyThumbs) { thumb in
                Color.clear
                    .frame(width: 38, height: 38)
                    .overlay {
                        Image(uiImage: thumb.image)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .allowsHitTesting(false)
                    }
                    .clipShape(.rect(cornerRadius: 9))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color(hex: 0xFFF6E6).opacity(0.4), lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(0.3), radius: 3, x: 0, y: 1)
            }
        }
    }
}

#Preview("Landed") {
    ZStack {
        Color(hex: 0x2B2218).ignoresSafeArea()
        MilestoneShareOverlayView(
            context: ShareMilestoneContext(
                title: "Launch the studio site",
                isLanded: true,
                stepsDone: 5,
                stepsTotal: 5,
                seasonName: "Keeping Up, Not Drowning",
                targetDate: Date(),
                completedDate: Date(),
                journeyThumbs: []
            ),
            options: MilestoneShareOptions(),
            mode: .composing,
            username: "jordan"
        )
    }
}

#Preview("In motion") {
    ZStack {
        Color(hex: 0x2B2218).ignoresSafeArea()
        MilestoneShareOverlayView(
            context: ShareMilestoneContext(
                title: "Run the half marathon",
                isLanded: false,
                stepsDone: 3,
                stepsTotal: 5,
                seasonName: "Body of Work",
                targetDate: nil,
                completedDate: nil,
                journeyThumbs: []
            ),
            options: MilestoneShareOptions(),
            mode: .composing,
            username: "jordan"
        )
    }
}
