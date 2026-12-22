//
//  ProfileStoreTests.swift
//  FrisFocusTests
//
//  REQ-381: a new avatar or header is downscaled, uploaded to the avatars
//  bucket in the person's own folder, and the previous object is removed.
//  The real ProfileStore runs against the stub Supabase (the network edge).
//

import XCTest
import UIKit
@testable import FrisFocus

@MainActor
final class ProfileStoreTests: StubTestCase {
    private let me = TestHarness.meId

    /// The JPEG inside a stored upload (the SDK wraps it in multipart).
    private func image(_ path: String) -> UIImage? {
        guard let blob = backend.blob("avatars", path) else { return nil }
        let soi = Data([0xFF, 0xD8, 0xFF])
        guard let start = blob.range(of: soi)?.lowerBound else { return UIImage(data: blob) }
        return UIImage(data: blob.subdata(in: start..<blob.endIndex))
    }

    private func big(_ w: CGFloat, _ h: CGFloat) -> UIImage { HarnessMedia.still(size: CGSize(width: w, height: h)) }

    private func objectPath(_ url: String) -> String? { ProfileStore.avatarObjectPath(from: url, myUserId: me) }

    func testImageUploadReplaces() async throws {
        signIn()
        backend.insert("profiles", [["id": me, "name": "Me"]])
        let store = ProfileStore()
        await store.load(myUserId: me, force: true)

        // First avatar: downscaled to 512, in my own folder.
        let first = await store.uploadAvatar(big(2000, 1500), myUserId: me)
        let firstURL = try XCTUnwrap(first)
        let firstPath = try XCTUnwrap(objectPath(firstURL), "stored under my own folder")
        XCTAssertTrue(firstPath.hasPrefix("\(me)/avatar_"))
        let stored = try XCTUnwrap(image(firstPath), "the uploaded bytes are an image")
        XCTAssertEqual(max(stored.size.width, stored.size.height), 512, accuracy: 1, "avatar longest side is 512")
        XCTAssertEqual(stored.size.width / stored.size.height, 2000.0 / 1500.0, accuracy: 0.02, "aspect kept")

        // Saving it makes it my avatar.
        let saved = await store.save(name: "Me", username: nil, email: nil, avatarUrl: firstURL, myUserId: me)
        XCTAssertTrue(saved)
        XCTAssertEqual(store.myProfile?.avatarUrl, firstURL)

        // Small images are not enlarged. Uploading a replacement retires the saved avatar's object.
        let tiny = await store.uploadAvatar(big(100, 100), myUserId: me)
        let tinyURL = try XCTUnwrap(tiny)
        let tinyPath = try XCTUnwrap(objectPath(tinyURL))
        XCTAssertEqual(try XCTUnwrap(image(tinyPath)).size.width, 100, accuracy: 1)
        XCTAssertNil(backend.blob("avatars", firstPath), "the previous avatar object is removed")
        let okTiny = await store.save(name: "Me", username: nil, email: nil, avatarUrl: tinyURL, myUserId: me)
        XCTAssertTrue(okTiny)

        // Replacing again removes that one and keeps only the new one.
        let second = await store.uploadAvatar(big(1600, 1600), myUserId: me)
        let secondPath = try XCTUnwrap(second.flatMap(objectPath))
        XCTAssertNotEqual(tinyPath, secondPath)
        XCTAssertNil(backend.blob("avatars", tinyPath), "the previous avatar object is removed")
        XCTAssertNotNil(backend.blob("avatars", secondPath), "the new avatar stays")
        XCTAssertEqual(try XCTUnwrap(image(secondPath)).size.width, 512, accuracy: 1)
        let okSecond = await store.save(name: "Me", username: nil, email: nil, avatarUrl: second, myUserId: me)
        XCTAssertTrue(okSecond)

        // Header: same folder, old header removed on replacement.
        let h1 = await store.uploadHeader(big(3000, 2000), myUserId: me)
        let h1URL = try XCTUnwrap(h1)
        let h1Path = try XCTUnwrap(objectPath(h1URL))
        XCTAssertTrue(h1Path.hasPrefix("\(me)/header_"))
        let ok1 = await store.save(name: "Me", username: nil, email: nil, avatarUrl: nil, header: .set(h1URL), myUserId: me)
        XCTAssertTrue(ok1)
        let h2 = await store.uploadHeader(big(3000, 2000), myUserId: me)
        let h2Path = try XCTUnwrap(h2.flatMap(objectPath))
        XCTAssertNil(backend.blob("avatars", h1Path), "the previous header object is removed")
        XCTAssertNotNil(backend.blob("avatars", h2Path))
        // The avatar was untouched by the header swap.
        XCTAssertNotNil(backend.blob("avatars", secondPath))

        // Taking the header away removes its file too, and clears the row.
        let ok2 = await store.save(name: "Me", username: nil, email: nil, avatarUrl: nil, header: .set(try XCTUnwrap(h2)), myUserId: me)
        XCTAssertTrue(ok2)
        let ok3 = await store.save(name: "Me", username: nil, email: nil, avatarUrl: nil, header: .remove, myUserId: me)
        XCTAssertTrue(ok3)
        XCTAssertNil(backend.blob("avatars", h2Path), "a removed header's object is removed")
        XCTAssertNil(store.myProfile?.headerUrl)
        XCTAssertNotNil(backend.blob("avatars", secondPath), "the avatar stays")
    }
}
