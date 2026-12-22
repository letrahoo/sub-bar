import SwiftUI
import AppKit

// Filled 24px paths from google/material-design-icons 4.0.0 (Apache-2.0).
// Embedded so both `swift run` and the standalone menu bar app work offline.
enum MaterialIcon: String, CaseIterable {
    case chart = "M5 9.2h3V19H5zM10.6 5h2.8v14h-2.8zm5.6 8H19v6h-2.8z"
    case refresh = "M17.65 6.35C16.2 4.9 14.21 4 12 4c-4.42 0-7.99 3.58-7.99 8s3.57 8 7.99 8c3.73 0 6.84-2.55 7.73-6h-2.08c-.82 2.33-3.04 4-5.65 4-3.31 0-6-2.69-6-6s2.69-6 6-6c1.66 0 3.14.69 4.22 1.78L13 11h7V4l-2.35 2.35z"
    case add = "M19 13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z"
    case pin = "M16,9V4l1,0c0.55,0,1-0.45,1-1v0c0-0.55-0.45-1-1-1H7C6.45,2,6,2.45,6,3v0c0,0.55,0.45,1,1,1l1,0v5c0,1.66-1.34,3-3,3h0v2h5.97v7l1,1l1-1v-7H19v-2h0C17.34,12,16,10.66,16,9z"
    case edit = "M3 17.25V21h3.75L17.81 9.94l-3.75-3.75L3 17.25zM20.71 7.04c.39-.39.39-1.02 0-1.41l-2.34-2.34c-.39-.39-1.02-.39-1.41 0l-1.83 1.83 3.75 3.75 1.83-1.83z"
    case open = "M19 19H5V5h7V3H5c-1.11 0-2 .9-2 2v14c0 1.1.89 2 2 2h14c1.1 0 2-.9 2-2v-7h-2v7zM14 3v2h3.59l-9.83 9.83 1.41 1.41L19 6.41V10h2V3h-7z"
    case link = "M3.9 12c0-1.71 1.39-3.1 3.1-3.1h4V7H7c-2.76 0-5 2.24-5 5s2.24 5 5 5h4v-1.9H7c-1.71 0-3.1-1.39-3.1-3.1zM8 13h8v-2H8v2zm9-6h-4v1.9h4c1.71 0 3.1 1.39 3.1 3.1s-1.39 3.1-3.1 3.1h-4V17h4c2.76 0 5-2.24 5-5s-2.24-5-5-5z"
    case check = "M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"
    case warning = "M1 21h22L12 2 1 21zm12-3h-2v-2h2v2zm0-4h-2v-4h2v4z"
    case clock = "M11.99 2C6.47 2 2 6.48 2 12s4.47 10 9.99 10C17.52 22 22 17.52 22 12S17.52 2 11.99 2zM12 20c-4.42 0-8-3.58-8-8s3.58-8 8-8 8 3.58 8 8-3.58 8-8 8zm.5-13H11v6l5.25 3.15.75-1.23-4.5-2.67z"
    case logout = "M17 7l-1.41 1.41L18.17 11H8v2h10.17l-2.58 2.58L17 17l5-5zM4 5h8V3H4c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h8v-2H4V5z"

    // Generic brand & category marks
    case pulse = "M3 10.5a1 1 0 0 1 2 0v3a1 1 0 0 1-2 0v-3zm4-3a1 1 0 0 1 2 0v9a1 1 0 0 1-2 0v-9zm4-3a1 1 0 0 1 2 0v15a1 1 0 0 1-2 0v-15zm4 3a1 1 0 0 1 2 0v9a1 1 0 0 1-2 0v-9zm4 3a1 1 0 0 1 2 0v3a1 1 0 0 1-2 0v-3z"
    case sparkle = "M11 2l2.1 6.4L19.5 10.5l-6.4 2.1L11 19l-2.1-6.4L2.5 10.5l6.4-2.1L11 2zm8 12l.9 2.6L22.5 17.5l-2.6.9L19 21l-.9-2.6L15.5 17.5l2.6-.9L19 14z"
    case hexagon = "M12 2L3.5 7v10L12 22l8.5-5V7L12 2zm0 2.3l6.5 3.8v7.8L12 19.7l-6.5-3.8V8.1L12 4.3zm-1.8 4.4L7.4 12l2.8 3.3 1.4-1.2L9.8 12l1.8-2.1-1.4-1.2zm3.6 0l-1.4 1.2L14.2 12l-1.8 2.1 1.4 1.2L16.6 12l-2.8-3.3z"
    case sunburst = "M11 2h2v5h-2V2zm0 15h2v5h-2v-5zM2 11h5v2H2v-2zm15 0h5v2h-5v-2zM4.9 6.3l1.4-1.4 3.6 3.6-1.4 1.4-3.6-3.6zm9.2 9.2l1.4-1.4 3.6 3.6-1.4 1.4-3.6-3.6zm5-9.2l-3.6 3.6-1.4-1.4 3.6-3.6 1.4 1.4zm-9.2 9.2l-3.6 3.6-1.4-1.4 3.6-3.6 1.4 1.4zM12 9a3 3 0 1 1 0 6 3 3 0 0 1 0-6z"
    case diamond = "M12 2C12.8 7.5 16.5 11.2 22 12c-5.5.8-9.2 4.5-10 10-.8-5.5-4.5-9.2-10-10 5.5-.8 9.2-4.5 10-10z"
    case moon = "M12 3a9 9 0 1 0 9 9c0-.46-.04-.92-.1-1.36a5.39 5.39 0 0 1-4.4 2.26 5.4 5.4 0 0 1-3.14-9.8c-.44-.06-.9-.1-1.36-.1z"
    case layers = "M11.99 18.54l-7.37-5.73L3 14.07l9 7 9-7-1.63-1.27-7.38 5.74zM12 16l7.36-5.73L21 9l-9-7-9 7 1.63 1.27L12 16z"
    case terminal = "M4 5h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2zm0 2v10h16V7H4zm2.6 2.2l3.8 2.8-3.8 2.8-1.2-1.6L7.3 12 5.4 10.8l1.2-1.6zM12 14h5v2h-5v-2z"
    case bolt = "M11 21h-1l1-7H7.5c-.58 0-.57-.32-.38-.66l.1-.16C8.48 10.94 10.42 7.54 13 3h1l-1 7h3.5c.49 0 .56.33.47.51l-.07.15C12.96 17.55 11 21 11 21z"
    case globe = "M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm6.93 9h-3.02a15.7 15.7 0 0 0-1.38-5.01A8.03 8.03 0 0 1 18.93 11zM12 4.04c.83 1.2 1.48 2.53 1.91 3.96h-3.82c.43-1.43 1.08-2.76 1.91-3.96zM4.26 14C4.1 13.36 4 12.69 4 12s.1-1.36.26-2h3.38c-.08.66-.14 1.32-.14 2s.06 1.34.14 2H4.26zm.81 2h2.95c.32 1.25.78 2.45 1.38 3.56A7.99 7.99 0 0 1 5.07 16zm2.95-8H5.07a7.99 7.99 0 0 1 4.33-3.56A15.65 15.65 0 0 0 8.02 8zM12 19.96c-.83-1.2-1.48-2.53-1.91-3.96h3.82c-.43 1.43-1.08 2.76-1.91 3.96zM14.34 14H9.66c-.09-.66-.16-1.32-.16-2s.07-1.35.16-2h4.68c.09.65.16 1.32.16 2s-.07 1.34-.16 2zm.25 5.56c.6-1.11 1.06-2.31 1.38-3.56h2.95a8.03 8.03 0 0 1-4.33 3.56zM16.36 14c.08-.66.14-1.32.14-2s-.06-1.34-.14-2h3.38c.16.64.26 1.31.26 2s-.1 1.36-.26 2h-3.38z"
    case wallet = "M21 7H5c-.55 0-1-.45-1-1s.45-1 1-1h14V3H5a3 3 0 0 0-3 3v12a3 3 0 0 0 3 3h16a1 1 0 0 0 1-1V8a1 1 0 0 0-1-1zm-4 9a1.5 1.5 0 1 1 0-3 1.5 1.5 0 0 1 0 3z"
    case bookmark = "M17 3H7c-1.1 0-2 .9-2 2v16l7-3 7 3V5c0-1.1-.9-2-2-2z"

    private static let images = Dictionary(uniqueKeysWithValues: allCases.map { icon in
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="\#(icon.rawValue)"/></svg>"#
        let image = NSImage(data: Data(svg.utf8))!
        image.isTemplate = true
        return (icon, image)
    })

    func glyph(_ size: CGFloat = 16) -> some View {
        Image(nsImage: Self.images[self]!).renderingMode(.template).resizable()
            .frame(width: size, height: size).accessibilityHidden(true)
    }

    func label(_ text: String, size: CGFloat = 16) -> some View {
        HStack(spacing: 4) { glyph(size); Text(text) }
    }
}

struct IconButton: View {
    let icon: MaterialIcon
    let title: String
    var selected = false
    var busy = false
    var quiet = false
    let action: () -> Void

    @State private var isHovered = false

    private var iconSize: CGFloat { quiet ? 14 : 15 }
    private var frameSize: CGFloat { quiet ? 24 : 27 }

    private var fgColor: Color {
        if selected {
            return quiet ? HCTheme.accent : HCTheme.bg
        }
        return isHovered ? HCTheme.textPrimary : (quiet ? HCTheme.textMuted : HCTheme.textSecondary)
    }

    private var bgColor: Color {
        if selected {
            return quiet ? HCTheme.accent.opacity(0.16) : HCTheme.accent
        }
        if quiet {
            return isHovered ? HCTheme.cardElevated : Color.clear
        }
        return isHovered ? HCTheme.cardElevated : HCTheme.card
    }

    var body: some View {
        Button(action: action) {
            Group {
                if busy { ProgressView().controlSize(.small) }
                else { icon.glyph(iconSize) }
            }
            .foregroundStyle(fgColor)
            .frame(width: frameSize, height: frameSize)
            .background(bgColor, in: RoundedRectangle(cornerRadius: 6.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
        .help(title)
    }
}
