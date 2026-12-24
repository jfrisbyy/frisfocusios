//
//  EditProfileView.swift
//  FrisFocus
//
//  Where the user shapes how friends see them: a tappable photo, a
//  display name, and a one-of-a-kind @username checked live as they
//  type. Saving writes through `ProfileStore`, which propagates the new
//  identity everywhere (home avatar, friends, circles, proofs).
//

import SwiftUI
import PhotosUI
import UIKit
import CoreLocation

/// Identifiable wrapper so `fullScreenCover(item:)` can present the
/// header crop screen for a freshly picked image.
private struct HeaderCropTarget: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// Identifiable wrapper for the circular avatar crop screen.
private struct AvatarCropTarget: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct EditProfileView: View {
    @Environment(AuthManager.self) private var auth
    @Environment(ProfileStore.self) private var profileStore
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var username: String = ""
    @State private var originalUsername: String = ""

    // Season look — how friends see this season on the profile poster.
    @State private var seasonCoverId: String?
    @State private var seasonAccentHex: String?
    @State private var seasonIntention: String = ""

    @State private var phone: String = ""
    @State private var originalPhone: String = ""

    @State private var nearYouOn: Bool = false
    @State private var nearYouBusy: Bool = false
    @State private var nearYouHint: String?
    @State private var location = LocationService()

    @State private var photoItem: PhotosPickerItem?
    @State private var avatarCropTarget: AvatarCropTarget?
    @State private var pickedImage: UIImage?

    @State private var headerPhotoItem: PhotosPickerItem?
    @State private var headerCropTarget: HeaderCropTarget?
    @State private var croppedHeader: UIImage?
    @State private var headerRemoved: Bool = false
    @State private var showHeaderStudio: Bool = false

    @State private var usernameStatus: UsernameStatus = .idle
    @State private var checkTask: Task<Void, Never>?
    @State private var isUploading: Bool = false
    @State private var didLoad: Bool = false

    private enum UsernameStatus {
        case idle, unchanged, checking, available, taken, invalid
    }

    private var myId: String? { auth.user?.id }

    private var currentPhotoURL: URL? {
        profileStore.myProfile?.photoURL ?? auth.user?.photoURL
    }

    private var currentHeaderURL: URL? { profileStore.myProfile?.headerURL }

    /// Whether the preview is currently showing a custom header —
    /// either freshly cropped or already saved (and not just removed).
    private var hasCustomHeader: Bool {
        croppedHeader != nil || (!headerRemoved && currentHeaderURL != nil)
    }

    /// The user's own signature color — the chosen season accent when
    /// set, else the auto-assigned account accent.
    private var myAccent: Color {
        if let seasonAccentHex { return Color(hex: seasonAccentHex) }
        if let myId { return Color(hex: RemoteIDMapper.accentHex(forRemoteId: myId)) }
        return Theme.textPrimary
    }

    /// The accent automatically assigned to this account — the
    /// "default" swatch in the accent picker.
    private var autoAccentHex: String? {
        myId.map { RemoteIDMapper.accentHex(forRemoteId: $0) }
    }

    private var initials: String {
        let fromName = name.split(separator: " ").prefix(2).compactMap { $0.first }
        if !fromName.isEmpty { return String(fromName).uppercased() }
        return profileStore.myProfile?.initials ?? auth.user?.initials ?? "?"
    }

    private var canSave: Bool {
        guard !profileStore.isSaving, !isUploading else { return false }
        switch usernameStatus {
        case .checking, .invalid, .taken: return false
        case .idle, .unchanged, .available: return true
        }
    }

    var body: some View {
        @Bindable var profileStore = profileStore

        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 28) {
                headerSection
                seasonLookSection
                nameField
                usernameField
                phoneField
                nearYouSection
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 40)
        }
        .background(Theme.warmWheat.ignoresSafeArea())
        .navigationTitle("Edit profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.warmWheat, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if profileStore.isSaving || isUploading {
                    ProgressView().tint(Theme.textPrimary)
                } else {
                    Button("Save") { Task { await save() } }
                        .font(.sans(16, weight: .semibold))
                        .foregroundStyle(canSave ? Theme.textPrimary : Theme.textTertiary)
                        .disabled(!canSave)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .task { loadInitialValues() }
        .onChange(of: photoItem) { _, newItem in
            guard let newItem else { return }
            Task { await loadPickedImage(newItem) }
        }
        .onChange(of: headerPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task { await loadPickedHeader(newItem) }
        }
        .fullScreenCover(item: $headerCropTarget) { target in
            ProfileHeaderCropView(image: target.image) { baked in
                croppedHeader = baked
                headerRemoved = false
            }
        }
        .fullScreenCover(isPresented: $showHeaderStudio) {
            // The studio saves the cover choice itself; mirror it into
            // local state so a later Save here doesn't revert it.
            HeaderStudioView(onSaved: { savedCoverId in
                seasonCoverId = savedCoverId
            })
            .environment(store)
            .environment(profileStore)
            .environment(auth)
        }
        .fullScreenCover(item: $avatarCropTarget) { target in
            AvatarCropView(image: target.image) { baked in
                pickedImage = baked
            }
        }
        .onChange(of: username) { _, newValue in
            let sanitized = ProfileStore.sanitizeUsername(newValue)
            if sanitized != newValue {
                username = sanitized
                return
            }
            scheduleUsernameCheck()
        }
        .alert("Something went wrong", isPresented: $profileStore.showError) {
            Button("OK") { }
        } message: {
            Text(profileStore.errorMessage ?? "Please try again.")
        }
    }

    // MARK: - Header + photo

    /// The classic profile layout: a live banner preview (the exact
    /// shape friends see) with the avatar overlapping its bottom edge.
    private var headerSection: some View {
        VStack(spacing: 0) {
            headerBanner

            photoPicker
                .offset(y: -46)
                .padding(.bottom, -46)

            Text("Tap to change your photo")
                .font(.sans(12, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 10)

            if hasCustomHeader {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeOut(duration: 0.2)) {
                        croppedHeader = nil
                        headerRemoved = true
                    }
                } label: {
                    Text("Remove header photo")
                        .font(.sans(12, weight: .medium))
                        .foregroundStyle(Theme.textPrimary.opacity(0.5))
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Banner preview at the profile hero's true aspect ratio. The
    /// signature color sits underneath, so the photo never flashes
    /// empty while loading — same as the real profile band.
    private var headerBanner: some View {
        ZStack(alignment: .bottomTrailing) {
            myAccent
                .aspectRatio(ProfileHeaderCropView.aspect, contentMode: .fit)
                .overlay {
                    headerImage
                        .allowsHitTesting(false)
                }
                .overlay(
                    LinearGradient(
                        colors: [Color.black.opacity(0.22), .clear, Color.black.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .allowsHitTesting(false)
                )
                .clipShape(.rect(cornerRadius: 20))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(Theme.textPrimary.opacity(0.08), lineWidth: 1)
                )

            StubbablePhotosPicker(selection: $headerPhotoItem, onStub: { headerCropTarget = HeaderCropTarget(image: $0) }) {
                ZStack {
                    Circle().fill(Theme.textPrimary)
                    Image(systemName: "photo.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textCream)
                }
                .frame(width: 34, height: 34)
                .overlay(Circle().stroke(Theme.warmWheat, lineWidth: 2))
            }
            .buttonStyle(.plain)
            .padding(10)
            .accessibilityLabel("Change header background")
            .accessibilityIdentifier("editProfile.headerPhoto")
        }
    }

    @ViewBuilder
    private var headerImage: some View {
        if let kind = seasonCoverId.flatMap(SeasonCoverKind.init(rawValue:)) {
            SeasonCoverView(kind: kind)
        } else if let croppedHeader {
            Image(uiImage: croppedHeader)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if !headerRemoved, let url = currentHeaderURL {
            CachedImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                myAccent
            }
        }
    }

    // MARK: - Your season look

    /// How friends see this season on the profile poster: the cover
    /// scene (or photo / accent band), the chosen accent color, and a
    /// short intention line. Saved with the rest of the profile.
    private var seasonLookSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("YOUR SEASON LOOK")
                .font(.sans(11, weight: .semibold))
                .tracking(1.5)
                .foregroundStyle(Theme.textPrimary.opacity(0.5))

            Text("The header, color, and line friends see behind “\(store.currentSeason.name.replacingOccurrences(of: " Season", with: ""))” on your profile.")
                .font(.sans(12, weight: .regular))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            // Header design moved to the full-screen studio — a live
            // preview of skies and photos exactly as friends see them.
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showHeaderStudio = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "paintbrush.fill")
                        .font(.sans(14, weight: .semibold))
                        .foregroundStyle(Theme.textCream)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.textPrimary))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Design your header")
                            .font(.sans(15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Skies & photos, previewed live")
                            .font(.sans(12, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.sans(12, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Theme.paperCream)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Theme.textPrimary.opacity(0.1), lineWidth: 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open the header studio")

            // Accent swatches.
            VStack(alignment: .leading, spacing: 8) {
                Text("YOUR COLOR")
                    .font(.sans(10, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textPrimary.opacity(0.45))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 10)], spacing: 10) {
                    ForEach(SeasonAccentPalette.options, id: \.self) { hex in
                        accentSwatch(hex)
                    }
                }
            }
            .padding(.top, 4)

            // Intention line.
            VStack(alignment: .leading, spacing: 8) {
                Text("THIS SEASON I’M…")
                    .font(.sans(10, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textPrimary.opacity(0.45))
                TextField("A short line about why this season", text: $seasonIntention, axis: .vertical)
                    .font(.serifItalic(15, weight: .regular))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1...2)
                    .accessibilityIdentifier("editProfile.intention")
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .background(Theme.paperCream)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Theme.textPrimary.opacity(0.1), lineWidth: 1)
                    )
                    .onChange(of: seasonIntention) { _, newValue in
                        if newValue.count > 80 { seasonIntention = String(newValue.prefix(80)) }
                    }
            }
            .padding(.top, 4)
        }
    }

    /// The "no cover" option — your header photo when set, else the
    /// plain accent band.
    private var photoCoverOption: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeOut(duration: 0.2)) { seasonCoverId = nil }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    myAccent
                    if let croppedHeader {
                        Image(uiImage: croppedHeader)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else if !headerRemoved, let url = currentHeaderURL {
                        CachedImage(url: url) { image in
                            image.resizable().aspectRatio(contentMode: .fill)
                        } placeholder: {
                            myAccent
                        }
                    }
                }
                .frame(width: 96, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            seasonCoverId == nil ? Theme.textPrimary : Theme.textPrimary.opacity(0.1),
                            lineWidth: seasonCoverId == nil ? 2 : 1
                        )
                )

                Text(hasCustomHeader ? "Your photo" : "Your color")
                    .font(.sans(11, weight: seasonCoverId == nil ? .semibold : .regular))
                    .foregroundStyle(seasonCoverId == nil ? Theme.textPrimary : Theme.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Use your photo or color as the profile background")
        .accessibilityAddTraits(seasonCoverId == nil ? [.isSelected] : [])
    }

    private func coverOption(_ kind: SeasonCoverKind) -> some View {
        let isSelected = seasonCoverId == kind.rawValue
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeOut(duration: 0.2)) { seasonCoverId = kind.rawValue }
        } label: {
            VStack(spacing: 6) {
                SeasonCoverView(kind: kind, animated: false)
                    .frame(width: 96, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isSelected ? Theme.textPrimary : Theme.textPrimary.opacity(0.1),
                                lineWidth: isSelected ? 2 : 1
                            )
                    )

                Text(kind.displayName)
                    .font(.sans(11, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(kind.displayName) cover")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func accentSwatch(_ hex: String) -> some View {
        let isSelected = (seasonAccentHex ?? autoAccentHex) == hex
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeOut(duration: 0.15)) {
                seasonAccentHex = hex == autoAccentHex ? nil : hex
            }
        } label: {
            ZStack {
                Circle().fill(Color(hex: hex))
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 36, height: 36)
            .overlay(
                Circle().strokeBorder(
                    isSelected ? Theme.textPrimary.opacity(0.6) : Theme.textPrimary.opacity(0.12),
                    lineWidth: isSelected ? 2 : 1
                )
            )
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Accent color")
        .accessibilityIdentifier("accent.\(hex)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var photoPicker: some View {
        StubbablePhotosPicker(selection: $photoItem, onStub: { avatarCropTarget = AvatarCropTarget(image: $0) }) {
            ZStack(alignment: .bottomTrailing) {
                avatar
                    .frame(width: 104, height: 104)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.sunWarm, lineWidth: 2))
                    .padding(4)
                    .background(Circle().fill(Theme.warmWheat))
                    .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)

                ZStack {
                    Circle().fill(Theme.textPrimary)
                    Image(systemName: "camera.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textCream)
                }
                .frame(width: 32, height: 32)
                .overlay(Circle().stroke(Theme.warmWheat, lineWidth: 2))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change your photo")
        .accessibilityIdentifier("editProfile.avatar")
    }

    @ViewBuilder
    private var avatar: some View {
        if let pickedImage {
            Image(uiImage: pickedImage).resizable().scaledToFill()
        } else if let url = currentPhotoURL {
            CachedImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                initialsDisc
            }
        } else {
            initialsDisc
        }
    }

    private var initialsDisc: some View {
        ZStack {
            Theme.textPrimary
            Text(initials)
                .font(.serif(38, weight: .medium))
                .foregroundStyle(Theme.textCream)
        }
    }

    // MARK: - Name

    private var nameField: some View {
        fieldCard(label: "DISPLAY NAME") {
            TextField("Your name", text: $name)
                .accessibilityIdentifier("editProfile.name")
                .font(.sans(16, weight: .regular))
                .foregroundStyle(Theme.textPrimary)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
        }
    }

    // MARK: - Username

    private var usernameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldCard(label: "USERNAME") {
                HStack(spacing: 4) {
                    Text("@")
                        .font(.sans(16, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                    TextField("username", text: $username)
                        .accessibilityIdentifier("editProfile.username")
                        .font(.sans(16, weight: .regular))
                        .foregroundStyle(Theme.textPrimary)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                    usernameStatusIcon
                }
            }
            usernameHint
        }
    }

    @ViewBuilder
    private var usernameStatusIcon: some View {
        switch usernameStatus {
        case .checking:
            ProgressView().controlSize(.small).tint(Theme.textTertiary)
        case .available:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.alertGreen)
        case .taken, .invalid:
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.alertRed)
        case .idle, .unchanged:
            EmptyView()
        }
    }

    @ViewBuilder
    private var usernameHint: some View {
        let (text, color): (String, Color) = {
            switch usernameStatus {
            case .available: return ("That handle is free.", Theme.alertGreen)
            case .taken: return ("That @username is already taken.", Theme.alertRed)
            case .invalid: return ("3–20 letters, numbers, or underscores.", Theme.alertRed)
            default: return ("Friends can find you by your @username.", Theme.textTertiary)
            }
        }()
        Text(text)
            .font(.sans(12, weight: .regular))
            .foregroundStyle(color)
            .padding(.leading, 4)
            .animation(.easeOut(duration: 0.2), value: usernameStatus)
    }

    // MARK: - Phone (matching only)

    private var phoneField: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldCard(label: "PHONE NUMBER") {
                TextField("Optional", text: $phone)
                    .accessibilityIdentifier("editProfile.phone")
                    .font(.sans(16, weight: .regular))
                    .foregroundStyle(Theme.textPrimary)
                    .keyboardType(.phonePad)
            }
            Text("Only used so friends with your number can find you from their contacts. Never shown to anyone.")
                .font(.sans(12, weight: .regular))
                .foregroundStyle(Theme.textTertiary)
                .padding(.leading, 4)
        }
    }

    // MARK: - Near you

    private var nearYouSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("NEAR YOU")
                .font(.sans(11, weight: .semibold))
                .tracking(1.5)
                .foregroundStyle(Theme.textPrimary.opacity(0.5))

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Appear in Near you")
                        .font(.sans(15, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                    Text(nearYouStatusText)
                        .font(.sans(12, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                if nearYouBusy {
                    ProgressView().tint(Theme.textTertiary)
                } else {
                    Toggle("Appear in Near you", isOn: $nearYouOn)
                        .labelsHidden()
                        .accessibilityIdentifier("editProfile.nearYou")
                        .tint(Theme.textPrimary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Theme.paperCream)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Theme.textPrimary.opacity(0.1), lineWidth: 1)
            )

            Text(nearYouHint ?? "Shares only a coarse, city-level area on Discover — never your exact position.")
                .font(.sans(12, weight: .regular))
                .foregroundStyle(nearYouHint == nil ? Theme.textTertiary : Theme.alertRed)
                .padding(.leading, 4)
        }
        .onChange(of: nearYouOn) { oldValue, newValue in
            guard oldValue != newValue, !nearYouBusy else { return }
            handleNearYouToggle(newValue)
        }
    }

    private var nearYouStatusText: String {
        if let area = profileStore.myProfile?.areaName, profileStore.nearYouEnabled {
            return "Near \(area)"
        }
        return profileStore.nearYouEnabled ? "On" : "Off"
    }

    /// A fixed position under the UI harness (the simulator has no GPS
    /// to grant); nil in production.
    private static var harnessFix: CLLocationCoordinate2D? {
        #if DEBUG
        return HarnessLocation.fix
        #else
        return nil
        #endif
    }

    private func handleNearYouToggle(_ turnOn: Bool) {
        guard let myId else { return }
        nearYouHint = nil
        if !turnOn {
            Task { await profileStore.setNearYou(areaKey: nil, areaName: nil, myUserId: myId) }
            return
        }
        nearYouBusy = true
        let stubbedFix = Self.harnessFix
        if stubbedFix == nil { location.requestPermissionIfNeeded() }
        Task {
            var waited = 0
            while stubbedFix == nil && location.coordinate == nil && waited < 24 {
                if location.authorizationStatus == .denied || location.authorizationStatus == .restricted { break }
                try? await Task.sleep(for: .milliseconds(250))
                waited += 1
            }
            if let coordinate = stubbedFix ?? location.coordinate {
                let ok = await profileStore.enableNearYou(
                    latitude: coordinate.latitude,
                    longitude: coordinate.longitude,
                    myUserId: myId
                )
                if !ok { nearYouOn = false }
            } else {
                nearYouOn = false
                nearYouHint = location.authorizationStatus == .denied || location.authorizationStatus == .restricted
                    ? "Location is off for FrisFocus. Allow it in Settings to use Near you."
                    : "Couldn't get your location just now. Try again in a moment."
            }
            nearYouBusy = false
        }
    }

    // MARK: - Shared field card

    private func fieldCard<Content: View>(
        label: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.sans(11, weight: .semibold))
                .tracking(1.5)
                .foregroundStyle(Theme.textPrimary.opacity(0.5))
            content()
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .background(Theme.paperCream)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Theme.textPrimary.opacity(0.1), lineWidth: 1)
                )
        }
    }

    // MARK: - Actions

    private func loadInitialValues() {
        guard !didLoad else { return }
        didLoad = true
        Task {
            if let myId {
                await profileStore.load(myUserId: myId)
                await profileStore.loadPhone(myUserId: myId)
            }
            let profile = profileStore.myProfile
            name = profile?.name ?? auth.user?.name ?? ""
            username = profile?.username ?? ""
            originalUsername = username
            usernameStatus = username.isEmpty ? .idle : .unchanged
            phone = profileStore.myPhone ?? ""
            originalPhone = phone
            nearYouOn = profileStore.nearYouEnabled
            seasonCoverId = store.currentSeason.coverId
            seasonAccentHex = store.currentSeason.accentHex
            seasonIntention = store.currentSeason.intention ?? ""
        }
    }

    private func loadPickedImage(_ item: PhotosPickerItem) async {
        if let data = try? await item.loadTransferable(type: Data.self),
           let image = UIImage(data: data) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            avatarCropTarget = AvatarCropTarget(image: image)
        }
        photoItem = nil
    }

    private func loadPickedHeader(_ item: PhotosPickerItem) async {
        if let data = try? await item.loadTransferable(type: Data.self),
           let image = UIImage(data: data) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            headerCropTarget = HeaderCropTarget(image: image)
        }
        headerPhotoItem = nil
    }

    private func scheduleUsernameCheck() {
        checkTask?.cancel()
        let candidate = username
        if candidate.isEmpty { usernameStatus = .idle; return }
        if candidate == originalUsername { usernameStatus = .unchanged; return }
        guard ProfileStore.isValidUsername(candidate) else { usernameStatus = .invalid; return }
        usernameStatus = .checking
        checkTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            if Task.isCancelled { return }
            guard let myId else { return }
            let available = await profileStore.isUsernameAvailable(candidate, myUserId: myId)
            if Task.isCancelled || candidate != username { return }
            usernameStatus = available ? .available : .taken
        }
    }

    private func save() async {
        guard let myId else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        var avatarUrl = profileStore.myProfile?.avatarUrl ?? auth.user?.picture
        if let pickedImage {
            isUploading = true
            let uploaded = await profileStore.uploadAvatar(pickedImage, myUserId: myId)
            isUploading = false
            guard let uploaded else { return }
            avatarUrl = uploaded
        }

        var headerEdit: ProfileHeaderEdit = .keep
        if let croppedHeader {
            isUploading = true
            let uploaded = await profileStore.uploadHeader(croppedHeader, myUserId: myId)
            isUploading = false
            guard let uploaded else { return }
            headerEdit = .set(uploaded)
        } else if headerRemoved, profileStore.myProfile?.headerUrl != nil {
            headerEdit = .remove
        }

        if phone.trimmingCharacters(in: .whitespaces) != originalPhone.trimmingCharacters(in: .whitespaces) {
            let phoneOk = await profileStore.savePhone(phone, myUserId: myId)
            guard phoneOk else { return }
        }

        // Accent + intention write through the season slice, which
        // republishes the public season card for friends. The header
        // cover is owned by the studio, so it's never touched here.
        store.setSeasonAccentAndIntention(
            accentHex: seasonAccentHex,
            intention: seasonIntention
        )

        let ok = await profileStore.save(
            name: name,
            username: username.isEmpty ? nil : username,
            email: auth.user?.email,
            avatarUrl: avatarUrl,
            header: headerEdit,
            myUserId: myId
        )
        if ok { dismiss() }
    }
}

#Preview {
    NavigationStack {
        EditProfileView()
            .environment(AuthManager())
            .environment(ProfileStore())
            .environment(Store())
    }
}
