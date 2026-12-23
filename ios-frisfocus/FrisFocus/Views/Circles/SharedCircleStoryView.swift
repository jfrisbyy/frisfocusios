//
//  SharedCircleStoryView.swift
//  FrisFocus
//
//  "Our story" for a synced circle: the chapter timeline every member
//  shares (circle_chapters on the server). Each chapter is a stretch of
//  the circle's life — what it ran as, when, and how it ended (completed,
//  set aside, returned). Calm, never a scoreboard, and nothing is ever
//  deleted: a goal set aside is only sleeping.
//

import SwiftUI

struct SharedCircleStoryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SocialSyncService.self) private var socialSync

    let circle: SharedCircle

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    intro
                    if circle.isClosed(), let end = circle.endDate {
                        Text("This circle's window closed on \(Self.day(end)). Everything you did together stays here.")
                            .font(.sans(13, weight: .regular))
                            .foregroundStyle(Theme.textPrimary.opacity(0.65))
                            .accessibilityIdentifier("ourStory.closed")
                    }
                    ForEach(circle.chapters.reversed()) { chapter in
                        chapterCard(chapter)
                    }
                    if let started = circle.createdAt {
                        foundingNote(started)
                    }
                    footerNote
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .background(Theme.warmWheat)
            .navigationTitle("Our story")
            // Clips older than the 30-day live window are history: they
            // load the first time someone opens Our story, so the whole
            // journey can be played back from here on.
            .task { await socialSync.loadCircleArchive(circleId: circle.id) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.sans(15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(circle.name.uppercased())
                .font(.sans(10, weight: .medium))
                .tracking(2)
                .foregroundStyle(Theme.textPrimary.opacity(0.5))
            Text("What we\u{2019}ve done together")
                .font(.serif(26, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func day(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d, yyyy"
        return f.string(from: date)
    }

    private func chapterKind(_ chapter: SharedCircleChapter) -> CircleKind {
        CircleKind.from(hasList: chapter.layers.contains("sharedList"), hasNumber: chapter.layers.contains("sharedNumber"))
    }

    private func chapterCard(_ chapter: SharedCircleChapter) -> some View {
        let kind = chapterKind(chapter)
        let tint = chapter.isCurrent ? kind.tint : Theme.textPrimary.opacity(0.45)
        let dates = [chapter.startedAt.map(Self.day), chapter.endedAt.map(Self.day)].compactMap { $0 }.joined(separator: " – ")
        return HStack(alignment: .top, spacing: 14) {
            Circle().fill(tint).frame(width: 14, height: 14).frame(width: 16).padding(.top, 4)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(dates.uppercased())
                        .font(.sans(9, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.textPrimary.opacity(0.5))
                    Spacer()
                    Text(chapter.outcomeLabel.uppercased())
                        .font(.sans(9, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(chapter.isCurrent ? Theme.textCream : Theme.textPrimary.opacity(0.7))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(chapter.isCurrent ? kind.tint : Theme.textPrimary.opacity(0.08)))
                }
                Text(chapter.title)
                    .font(.serif(19, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                if let detail = chapter.detail {
                    Text(detail)
                        .font(.sans(13, weight: .regular))
                        .foregroundStyle(Theme.textPrimary.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .fill(tint.opacity(0.1))
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(chapter.title), \(chapter.outcomeLabel)")
        .accessibilityIdentifier("ourStory.chapter")
    }

    private func foundingNote(_ started: Date) -> some View {
        Label("Together since \(Self.day(started))", systemImage: "sparkles")
            .font(.sans(12, weight: .regular))
            .foregroundStyle(Theme.textPrimary.opacity(0.55))
            .labelStyle(.titleAndIcon)
    }

    private var footerNote: some View {
        Text("Nothing here is ever deleted. Add a goal, set one aside, or run both \u{2014} a goal set aside is only sleeping, ready to pick back up.")
            .font(.serifItalic(12, weight: .regular))
            .foregroundStyle(Theme.textPrimary.opacity(0.45))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
    }
}
