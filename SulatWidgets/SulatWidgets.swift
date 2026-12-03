import AppIntents
import SwiftUI
import WidgetKit
import UIKit

enum WidgetTheme: String, AppEnum {
    case warmPaper, sage, ocean, rose, graphite
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Theme"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .warmPaper: "Warm Paper", .sage: "Sage", .ocean: "Ocean", .rose: "Rose", .graphite: "Graphite"
    ]
    var theme: JournalTheme { JournalTheme(rawValue: rawValue) ?? .warmPaper }
}
struct WidgetAppearanceIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Capture appearance"
    static let description = IntentDescription("Choose a palette for this widget. The widget never reads your journal.")
    @Parameter(title: "Theme", default: .warmPaper) var theme: WidgetTheme
}
struct CaptureTimelineEntry: TimelineEntry { let date: Date; let theme: WidgetTheme }
struct CaptureProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CaptureTimelineEntry { .init(date: Date(), theme: .warmPaper) }
    func snapshot(for configuration: WidgetAppearanceIntent, in context: Context) async -> CaptureTimelineEntry { .init(date: Date(), theme: configuration.theme) }
    func timeline(for configuration: WidgetAppearanceIntent, in context: Context) async -> Timeline<CaptureTimelineEntry> {
        Timeline(entries: [.init(date: Date(), theme: configuration.theme)], policy: .never)
    }
}
struct CaptureWidgetView: View {
    let entry: CaptureTimelineEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode
    @ScaledMetric(relativeTo: .title2) private var emotionSize = 22.0
    private var palette: ThemePalette { entry.theme.theme.palette(dark: colorScheme == .dark) }
    private let emojis = ["😞", "🙁", "😐", "🙂", "😄"]
    private let levels = ["Very unpleasant", "Unpleasant", "Neutral", "Pleasant", "Very pleasant"]
    var body: some View {
        Group {
            switch family {
            case .systemMedium:
                VStack(alignment: .leading, spacing: 8) {
                    Link(destination: CaptureAction.write.url()) { Label("Write in Sulat", systemImage: "square.and.pencil").font(.headline).frame(minHeight: 44) }
                    HStack(spacing: 0) {
                        ForEach(1...5, id: \.self) { level in
                            Link(destination: CaptureAction.emotion(level).url()) {
                                emotionGlyph(emojis[level - 1]).frame(maxWidth: .infinity, minHeight: 44)
                            }.accessibilityLabel("Choose " + levels[level - 1] + " in Sulat")
                        }
                    }
                    Text("Open, unlock and confirm to save").font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
                }
            case .accessoryCircular: Image(systemName: "square.and.pencil").accessibilityLabel("Write in Sulat")
            case .accessoryRectangular: Label("Write in Sulat", systemImage: "square.and.pencil").font(.headline)
            default:
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "square.and.pencil").font(.title)
                    Text("Write in Sulat").font(.headline)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(palette.text.color)
        .tint(palette.primary.color)
        .containerBackground(palette.background.color, for: .widget)
        .widgetURL(CaptureAction.write.url())
    }
    @ViewBuilder private func emotionGlyph(_ emoji: String) -> some View {
        if #available(iOSApplicationExtension 18, *), renderingMode == .accented {
            // Accenting Text emoji uses only its silhouette, making all five faces identical.
            // Keep the native Apple glyph's colors while the system styles the rest of the widget.
            Image(uiImage: Self.emojiImage(emoji))
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .aspectRatio(contentMode: .fit)
                .frame(width: emotionSize * 1.3, height: emotionSize * 1.3)
        } else {
            Text(emoji).font(.title2)
        }
    }
    private static func emojiImage(_ emoji: String) -> UIImage {
        let text = NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: 64)])
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: text.size(), format: format).image { _ in
            text.draw(at: .zero)
        }
    }
}
struct SulatCaptureWidget: Widget {
    let kind = "SulatCapture"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WidgetAppearanceIntent.self, provider: CaptureProvider()) { CaptureWidgetView(entry: $0) }
            .configurationDisplayName("Sulat Capture")
            .description("Open Sulat to write or choose an emotion. Unlock and confirm inside the app.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
@main struct SulatWidgets: WidgetBundle { var body: some Widget { SulatCaptureWidget() } }
