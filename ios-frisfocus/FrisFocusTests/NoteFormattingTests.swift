//
//  NoteFormattingTests.swift
//  FrisFocusTests
//
//  REQ-115: light formatting. Bullets, numbers, checkboxes, headings and
//  bold markers render formatted, and the stored text round-trips
//  unchanged (through the renderer and through a save/load of the note).
//

import XCTest
import UIKit
@testable import FrisFocus

final class NoteFormattingTests: XCTestCase {

    private let cfg = NoteFormatting.Config.journal(bodySize: 16, lineSpacing: 6, italic: false)

    private let body = [
        "# Week one",
        "• bread",
        "- eggs",
        "1. call the clinic",
        "2) book the room",
        "☐ water the plants",
        "☑ post the letter",
        "\t• nested bullet",
        "a **bold** word",
        "plain line",
    ].joined(separator: "\n")

    /// Attributes at the first character of `needle` inside the rendered body.
    private func attrs(_ rendered: NSAttributedString, at needle: String) -> [NSAttributedString.Key: Any] {
        let range = (rendered.string as NSString).range(of: needle)
        XCTAssertNotEqual(range.location, NSNotFound, "\(needle) is in the rendered text")
        return rendered.attributes(at: range.location, effectiveRange: nil)
    }

    private func font(_ a: [NSAttributedString.Key: Any]) -> UIFont { a[.font] as! UIFont }
    private func color(_ a: [NSAttributedString.Key: Any]) -> UIColor { a[.foregroundColor] as! UIColor }
    private func isBold(_ f: UIFont) -> Bool { f.fontDescriptor.symbolicTraits.contains(.traitBold) }

    func testRoundTrip() throws {
        // Parsing: each line carries the marker it was written with.
        let lines = body.components(separatedBy: "\n").map { NoteFormatting.parse(Substring($0)) }
        XCTAssertEqual(lines[0].marker, .heading)
        XCTAssertEqual(lines[1].marker, .bullet)
        XCTAssertEqual(lines[2].marker, .dash)
        XCTAssertEqual(lines[3].marker, .numbered(1, closeParen: false))
        XCTAssertEqual(lines[4].marker, .numbered(2, closeParen: true))
        XCTAssertEqual(lines[5].marker, .checkbox(false))
        XCTAssertEqual(lines[6].marker, .checkbox(true))
        XCTAssertEqual(lines[7].marker, .bullet)
        XCTAssertEqual(lines[7].indent, 1)
        XCTAssertEqual(lines[8].marker, .none)
        XCTAssertEqual(lines[9].marker, .none)
        XCTAssertEqual(String(lines[3].content), "call the clinic")

        // Rendering: character for character the same text.
        let rendered = NoteFormatting.attributed(body, cfg: cfg)
        XCTAssertEqual(rendered.string, body, "rendering adds or removes nothing")

        // Heading: larger than body text.
        XCTAssertGreaterThan(font(attrs(rendered, at: "Week one")).pointSize, cfg.bodyFont.pointSize)
        XCTAssertEqual(font(attrs(rendered, at: "plain line")).pointSize, cfg.bodyFont.pointSize)

        // List markers are drawn in the accent, content in the text color.
        XCTAssertEqual(color(attrs(rendered, at: "• bread")), cfg.accentColor)
        XCTAssertEqual(color(attrs(rendered, at: "- eggs")), cfg.accentColor)
        XCTAssertEqual(color(attrs(rendered, at: "1. ")), cfg.accentColor)
        XCTAssertEqual(color(attrs(rendered, at: "2) ")), cfg.accentColor)
        XCTAssertEqual(color(attrs(rendered, at: "bread")), cfg.textColor)

        // Checkboxes: open in the accent, checked in green and struck through.
        XCTAssertEqual(color(attrs(rendered, at: "☐ ")), cfg.accentColor)
        XCTAssertEqual(color(attrs(rendered, at: "☑ ")), cfg.checkedColor)
        XCTAssertNotNil(attrs(rendered, at: "post the letter")[.strikethroughStyle])
        XCTAssertNil(attrs(rendered, at: "water the plants")[.strikethroughStyle])

        // Nesting indents the paragraph.
        let nested = attrs(rendered, at: "nested bullet")[.paragraphStyle] as! NSParagraphStyle
        XCTAssertGreaterThan(nested.firstLineHeadIndent, 0)

        // Bold: only the words between the markers.
        XCTAssertTrue(isBold(font(attrs(rendered, at: "bold"))))
        XCTAssertFalse(isBold(font(attrs(rendered, at: "word"))))
        XCTAssertFalse(isBold(font(attrs(rendered, at: "plain line"))))

        // An unclosed marker is not bold to the end of the line.
        let open = NoteFormatting.attributed("a **dangling marker", cfg: cfg)
        XCTAssertEqual(open.string, "a **dangling marker")
        XCTAssertFalse(isBold(font(attrs(open, at: "dangling"))))

        // Save and load: the stored body is exactly what was written.
        let note = Note(body: body)
        let data = try JSONEncoder().encode(note)
        let back = try JSONDecoder().decode(Note.self, from: data)
        XCTAssertEqual(back.body, body)
        XCTAssertEqual(NoteFormatting.attributed(back.body ?? "", cfg: cfg).string, body)
    }
}
