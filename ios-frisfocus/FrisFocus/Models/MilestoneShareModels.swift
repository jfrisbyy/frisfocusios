//
//  MilestoneShareModels.swift
//  FrisFocus
//
//  Data for sharing a milestone — the season's biggest moments. The
//  milestone share camera renders a live overlay (flag mark, serif
//  title, progress / LANDED stamp, season name, timeline, and a strip
//  of journey photos) entirely from these values. Everything is
//  computed locally; no API calls anywhere in the flow.
//
//  A milestone card never shows points (VISION §11): the context does
//  not even carry the milestone's value, and there is no layer for it.
//

import Foundation
import UIKit

/// One journey photo pre-loaded as a small thumbnail for the overlay
/// strip. Equality compares ids only — the pixels never change for a
/// given attachment.
struct MilestoneJourneyThumb: Identifiable, Equatable {
    let id: UUID
    let image: UIImage

    static func == (lhs: MilestoneJourneyThumb, rhs: MilestoneJourneyThumb) -> Bool {
        lhs.id == rhs.id
    }
}

/// Everything the milestone overlay needs, frozen at the moment the
/// camera opens. Mid-journey shares show current progress; landed
/// ones get the checkered flag and the LANDED stamp.
struct ShareMilestoneContext: Equatable {
    var title: String
    var isLanded: Bool
    var stepsDone: Int
    var stepsTotal: Int
    var seasonName: String
    var targetDate: Date?
    var completedDate: Date?
    var journeyThumbs: [MilestoneJourneyThumb]

    private static func dayText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date).uppercased()
    }

    /// "AIMED AT OCT 12 → LANDED OCT 9" once complete (just "LANDED
    /// OCT 9" without a target date); "AIMED AT OCT 12" on the road,
    /// "ON THE ROAD" when no date was set.
    var timelineText: String {
        if isLanded, let completedDate {
            let landed = "LANDED \(Self.dayText(completedDate))"
            if let targetDate { return "AIMED AT \(Self.dayText(targetDate)) → \(landed)" }
            return landed
        }
        if let targetDate { return "AIMED AT \(Self.dayText(targetDate))" }
        return "ON THE ROAD"
    }

    /// "3 OF 5 STEPS" mid-journey (or "IN MOTION" without steps);
    /// the landed state renders the stamp instead.
    var progressText: String {
        guard !isLanded else { return "LANDED" }
        if stepsTotal > 0 { return "\(stepsDone) OF \(stepsTotal) STEPS" }
        return "IN MOTION"
    }
}

/// The user's disclosure choices for the milestone card. The title and
/// flag mark have no toggle — they are the card. There is deliberately
/// no points toggle: a milestone share never shows points (an old saved
/// `showPoints` key is simply ignored). Persisted so choices stick
/// between shares.
struct MilestoneShareOptions: Equatable, Codable {
    var showProgress: Bool = true
    var showSeasonName: Bool = true
    var showTimeline: Bool = true
    var showJourneyStrip: Bool = true

    private static let defaultsKey = "share.milestone.options"

    /// The last-used options, or the defaults on first share.
    static func load() -> MilestoneShareOptions {
        guard
            let data = UserDefaults.standard.data(forKey: defaultsKey),
            let saved = try? JSONDecoder().decode(MilestoneShareOptions.self, from: data)
        else {
            return MilestoneShareOptions()
        }
        return saved
    }

    /// Remember the current choices for next time.
    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.defaultsKey)
    }
}

// MARK: - Card anatomy

/// One piece of the milestone card, top to bottom. The overlay view
/// draws exactly these parts, so what a test reads here is what the
/// viewfinder shows and what leaves the app.
enum MilestoneCardPart: Equatable {
    case journeyStrip(count: Int)
    case flag(landed: Bool)
    case eyebrow(String)
    case title(String)
    case progress(String)
    case landedStamp(String)
    case seasonName(String)
    case timeline(String)
    case attribution(String)

    enum Kind: Equatable {
        case journeyStrip, flag, eyebrow, title, progress, landedStamp, seasonName, timeline, attribution
    }

    var kind: Kind {
        switch self {
        case .journeyStrip: return .journeyStrip
        case .flag: return .flag
        case .eyebrow: return .eyebrow
        case .title: return .title
        case .progress: return .progress
        case .landedStamp: return .landedStamp
        case .seasonName: return .seasonName
        case .timeline: return .timeline
        case .attribution: return .attribution
        }
    }

    /// The words this part puts on the card, if any.
    var text: String? {
        switch self {
        case .journeyStrip, .flag: return nil
        case .eyebrow(let t), .title(let t), .progress(let t), .landedStamp(let t),
             .seasonName(let t), .timeline(let t), .attribution(let t):
            return t
        }
    }
}

/// The identity line on anything that leaves the app.
enum ShareAttribution {
    static func line(username: String) -> String {
        "@\(username.uppercased()) · FRISFOCUS"
    }
}

extension ShareMilestoneContext {
    /// The card's parts for these choices. Title, flag and eyebrow are
    /// always there; the four toggles add their lines; the attribution
    /// closes the card whenever the overlay mode carries it.
    func cardParts(options: MilestoneShareOptions, mode: ShareOverlayMode, username: String) -> [MilestoneCardPart] {
        var parts: [MilestoneCardPart] = []
        if options.showJourneyStrip && !journeyThumbs.isEmpty {
            parts.append(.journeyStrip(count: journeyThumbs.count))
        }
        parts.append(.flag(landed: isLanded))
        parts.append(.eyebrow("MILESTONE"))
        parts.append(.title(title))
        if options.showProgress {
            parts.append(isLanded ? .landedStamp("LANDED") : .progress(progressText))
        }
        if options.showSeasonName { parts.append(.seasonName(seasonName)) }
        if options.showTimeline { parts.append(.timeline(timelineText)) }
        if mode.showsAttribution { parts.append(.attribution(ShareAttribution.line(username: username))) }
        return parts
    }
}

// MARK: - Context builder

extension Store {
    /// Freezes a milestone into its share context, pre-loading up to
    /// five journey photos as small thumbnails for the overlay strip.
    func milestoneShareContext(for milestone: Milestone, journeyThumbs: [MilestoneJourneyThumb]? = nil) -> ShareMilestoneContext {
        let thumbs: [MilestoneJourneyThumb] = journeyThumbs ?? milestone.photoAttachments
            .suffix(5)
            .compactMap { attachment in
                guard let image = MilestoneMediaStore.image(for: attachment) else { return nil }
                return MilestoneJourneyThumb(
                    id: attachment.id,
                    image: Self.shareThumb(image, maxDimension: 280)
                )
            }
        return ShareMilestoneContext(
            title: milestone.title.isEmpty ? "Untitled milestone" : milestone.title,
            isLanded: milestone.isCompleted,
            stepsDone: milestone.steps.filter(\.isCompleted).count,
            stepsTotal: milestone.steps.count,
            seasonName: currentSeason.name,
            targetDate: milestone.targetDate,
            completedDate: milestone.completedDate,
            journeyThumbs: thumbs
        )
    }

    /// Downscales a journey photo to a small square-ish thumb so the
    /// overlay renders fast on the live viewfinder and in the export.
    private static func shareThumb(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
