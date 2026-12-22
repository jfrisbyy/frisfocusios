//
//  CircleGraphService+HeaderPhoto.swift
//  FrisFocus
//
//  The circle's shared header photo (VISION §15): the owner or an admin
//  picks a photo, it goes up to Storage under their own folder of the
//  public avatars bucket, and the circle row points at it so every
//  member's hero shows the same banner.
//

import Foundation
import Supabase
import UIKit

extension CircleGraphService {
    /// Upload `image` and make it the circle's header. False (with the
    /// error shown) when it couldn't; nothing changes for anyone then.
    @discardableResult
    func changeHeaderPhoto(_ image: UIImage, circleId: UUID, myUserId: String) async -> Bool {
        guard let circle = circles.first(where: { $0.id == circleId }), circle.canManageTasks(myUserId) else {
            fail("Only the circle's owner or an admin can change the photo.", CircleGovernanceError.notPermitted)
            return false
        }
        guard let data = Self.headerJPEG(image) else {
            fail("Couldn't process that photo.", CircleGovernanceError.notPermitted)
            return false
        }
        let path = "\(myUserId)/circle_\(circleId.uuidString.lowercased())_\(UUID().uuidString.lowercased()).jpg"
        do {
            _ = try await supabase.storage
                .from("avatars")
                .upload(path, data: data, options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: true))
            let url = try supabase.storage.from("avatars").getPublicURL(path: path)
            await setHeaderPhoto(circleId: circleId, url: url.absoluteString, myUserId: myUserId)
            return !showError
        } catch {
            fail("Couldn't upload the photo.", error)
            return false
        }
    }

    /// A banner-sized JPEG: the long side at most 1400 points.
    nonisolated static func headerJPEG(_ image: UIImage, maxDimension: CGFloat = 1400) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxDimension / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.82)
    }
}
