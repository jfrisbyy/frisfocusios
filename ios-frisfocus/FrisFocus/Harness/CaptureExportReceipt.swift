//
//  CaptureExportReceipt.swift
//  FrisFocus
//
//  DEBUG ONLY. A UI test can't look inside the photo the editor exports,
//  so under the UI harness the editor hands its finished JPEG here and
//  this compares its pixels with two references rendered by the same
//  flattening code: the filtered photo with no overlays, and the
//  unfiltered photo. A caption, a sticker or a drawing "is in the
//  export" when the exported pixels under it differ from the plain
//  render; the filter is in it when the plain render differs from the
//  unfiltered one. The probe reports the result.
//

#if DEBUG
import Observation
import UIKit

@MainActor
@Observable
final class CaptureExportReceipt {
    static let shared = CaptureExportReceipt()
    /// Observed, so the probe re-renders when an export lands.
    private(set) var last: [String: Any]?

    struct Overlay {
        let name: String
        /// Normalized (0…1) rect the overlay covers on the canvas.
        let rect: CGRect
    }

    func record(exported: Data, plain: Data?, unfiltered: Data?, filter: String,
                captions: [Overlay], stickers: [Overlay], drawing: Overlay?) {
        guard TestHarness.isUITest else { return }
        let w = 90, h = 160
        let out = Self.pixels(exported, w: w, h: h)
        let base = plain.flatMap { Self.pixels($0, w: w, h: h) }
        let raw = unfiltered.flatMap { Self.pixels($0, w: w, h: h) }

        func changed(_ o: Overlay) -> Bool {
            guard let out, let base else { return false }
            return Self.changedFraction(out, base, w: w, h: h, in: o.rect) > 0.03
        }
        var receipt: [String: Any] = [
            "bytes": exported.count,
            "filter": filter,
            "filterApplied": (base != nil && raw != nil) ? Self.diff(base!, raw!, w: w, h: h, in: CGRect(x: 0, y: 0, width: 1, height: 1)) > 3 : false,
            "captions": captions.map { ["text": $0.name, "inExport": changed($0)] as [String: Any] },
            "stickers": stickers.map { ["title": $0.name, "inExport": changed($0)] as [String: Any] },
        ]
        receipt["drawing"] = drawing.map { ["inExport": changed($0)] as [String: Any] } ?? NSNull()
        last = receipt
    }

    /// RGBA bytes of the image drawn at a fixed small size.
    private static func pixels(_ data: Data, w: Int, h: Int) -> [UInt8]? {
        guard let image = UIImage(data: data)?.cgImage else { return nil }
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let ok = buffer.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? buffer : nil
    }

    /// Share of pixels inside a normalized rect (a little padded) that
    /// visibly changed.
    private static func changedFraction(_ a: [UInt8], _ b: [UInt8], w: Int, h: Int, in rect: CGRect) -> Double {
        let r = rect.insetBy(dx: -0.02, dy: -0.02)
        let x0 = max(0, Int(r.minX * Double(w))), x1 = min(w, max(x0 + 1, Int(r.maxX * Double(w))))
        let y0 = max(0, Int(r.minY * Double(h))), y1 = min(h, max(y0 + 1, Int(r.maxY * Double(h))))
        var changed = 0.0, count = 0.0
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * w + x) * 4
                let d = (0..<3).map { abs(Int(a[i + $0]) - Int(b[i + $0])) }.max() ?? 0
                if d > 40 { changed += 1 }
                count += 1
            }
        }
        return count > 0 ? changed / count : 0
    }

    /// Mean absolute channel difference inside a normalized rect (top-left origin).
    private static func diff(_ a: [UInt8], _ b: [UInt8], w: Int, h: Int, in rect: CGRect) -> Double {
        let x0 = max(0, Int(rect.minX * Double(w))), x1 = min(w, max(x0 + 1, Int(rect.maxX * Double(w))))
        let y0 = max(0, Int(rect.minY * Double(h))), y1 = min(h, max(y0 + 1, Int(rect.maxY * Double(h))))
        var total = 0.0, count = 0.0
        for y in y0..<y1 {
            // Bitmap memory runs top row first.
            let row = y * w * 4
            for x in x0..<x1 {
                let i = row + x * 4
                for c in 0..<3 { total += abs(Double(a[i + c]) - Double(b[i + c])) }
                count += 3
            }
        }
        return count > 0 ? total / count : 0
    }
}
#endif
