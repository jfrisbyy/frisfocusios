//
//  StubbablePhotosPicker.swift
//  FrisFocus
//
//  The system photo picker, wrapped so the UI harness can stand in for
//  it. The picker runs out of process and a UI test can't drive it, so
//  under `-FFStubPhotos` (DEBUG only) tapping it hands the same code a
//  recognizable still instead. Production is a plain PhotosPicker.
//

import SwiftUI
import PhotosUI
import UIKit

struct StubbablePhotosPicker<Label: View>: View {
    @Binding var selection: PhotosPickerItem?
    /// Size of the still the harness hands over.
    var stubSize: CGSize = CGSize(width: 1600, height: 1200)
    /// Called with the harness still. Never called in production.
    var onStub: (UIImage) -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        #if DEBUG
        if HarnessMedia.stubPhotos {
            Button { onStub(HarnessMedia.still(size: stubSize)) } label: { label() }
        } else {
            PhotosPicker(selection: $selection, matching: .images, photoLibrary: .shared()) { label() }
        }
        #else
        PhotosPicker(selection: $selection, matching: .images, photoLibrary: .shared()) { label() }
        #endif
    }
}
