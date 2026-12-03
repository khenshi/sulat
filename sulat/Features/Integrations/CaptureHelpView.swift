import SwiftUI

struct CaptureHelpView: View {
    @Environment(\.journalPalette) private var palette
    var body: some View {
        Form {
            Section("Widgets") {
                Text("Add Sulat from your Home Screen or Lock Screen widget gallery. Write opens the journal editor. The medium widget also offers five emotion choices.")
                Text("Edit each Home Screen widget to choose its color theme. Widget appearance follows the system and may use system tinting.")
            }.listRowBackground(palette.surface.color)
            Section("Siri & Shortcuts") {
                Text("Find Sulat in the Shortcuts app. Use Write in Sulat or Choose Emotion in Sulat. You can also try saying “Write in Sulat” or “Choose an emotion in Sulat” to Siri when available.")
                Text("Siri availability and recognition depend on your Apple settings. Siri may process or retain speech and your selected emotion under those settings; it is not always on-device or offline.")
            }.listRowBackground(palette.surface.color)
            Section("You stay in control") {
                Text("Unlock your device and journal when required. An external emotion choice opens Sulat for confirmation; it does not save in the background. Writing is saved through the usual journal editor.")
                Text("Existing editing and open sheets come first. One capture can wait up to two minutes. Backgrounding or locking Sulat cancels a waiting capture.")
                Text("Widgets show generic actions only. They do not read journal entries, keys or emotion history.")
            }.listRowBackground(palette.surface.color)
        }
        .scrollContentBackground(.hidden).background(palette.background.color)
        .navigationTitle("Widgets & Shortcuts").navigationBarTitleDisplayMode(.inline)
    }
}
