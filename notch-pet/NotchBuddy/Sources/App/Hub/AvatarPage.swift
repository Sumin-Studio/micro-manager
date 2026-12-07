import SwiftUI

/// The character in the notch: the existing avatar settings, on the paper sheet.
struct AvatarPage: View {
    var body: some View {
        HubScrollPage(page: .avatar) {
            AvatarSettingsView()
                .font(.plex(size: 12))
        }
    }
}
