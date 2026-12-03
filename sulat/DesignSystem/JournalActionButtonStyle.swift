import SwiftUI

struct JournalActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    let palette: ThemePalette
    let prominent: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body).fontWeight(.semibold)
            .foregroundStyle(enabled ? (prominent ? palette.onPrimary.color : palette.primary.color) : palette.secondary.color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44).padding(8)
            .background(enabled && prominent ? palette.primary.color : palette.surface.color, in: RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
