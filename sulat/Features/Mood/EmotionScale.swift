import SwiftUI

/// The same five choices create a timestamped entry on Today or edit optional metadata in the journal.
struct EmotionScale: View {
    @Environment(\.journalPalette) private var palette
    @ScaledMetric(relativeTo: .largeTitle) private var cellSize = 48.0
    @ScaledMetric(relativeTo: .caption) private var labelWidth = 44.0
    let selected: Int?
    let identifier: String
    var logging = false
    var customFaces = false
    private let shortLabels = ["Low", "Down", "Okay", "Good", "Great"]
    let choose: (Int) -> Void
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { choices }.fixedSize(horizontal: true, vertical: false)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: max(56, cellSize + 16, customFaces ? labelWidth + 12 : 0)))], spacing: 12) { choices }
        }
    }
    private var choices: some View {
        ForEach(1...5, id: \.self) { level in
            Button { choose(level) } label: {
                VStack(spacing: 8) {
                    if customFaces {
                        TodayMoodFace(level: level).frame(width: cellSize * 0.875, height: cellSize * 0.875)
                        Text(shortLabels[level - 1]).font(.caption).foregroundStyle(palette.text.color)
                            .fixedSize().accessibilityHidden(true)
                    } else {
                        Text(MoodCheckIn.emojis[level - 1]).font(.largeTitle)
                    }
                }
                    .frame(minWidth: 44, minHeight: 44).padding(6)
                    .background(palette.surface.color, in: RoundedRectangle(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).stroke(selected == level ? palette.primary.color : .clear, lineWidth: 2) }
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel((logging ? "Log " : "") + MoodCheckIn.levels[level - 1])
                .accessibilityAddTraits(selected == level ? .isSelected : [])
                .accessibilityIdentifier(identifier + "-\(level)")
        }
    }
}


/// Original vector faces for Today; canonical mood values and accessibility labels stay unchanged.
private struct TodayMoodFace: View {
    @Environment(\.journalPalette) private var palette
    let level: Int
    var body: some View {
        Canvas { context, size in
            let unit = min(size.width, size.height)
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }
            var outline = Path()
            outline.move(to: point(0.5, 0.07))
            outline.addCurve(to: point(0.93, 0.5), control1: point(0.77, 0.04), control2: point(0.96, 0.24))
            outline.addCurve(to: point(0.5, 0.93), control1: point(0.96, 0.78), control2: point(0.75, 0.96))
            outline.addCurve(to: point(0.07, 0.5), control1: point(0.23, 0.96), control2: point(0.04, 0.76))
            outline.addCurve(to: point(0.5, 0.07), control1: point(0.04, 0.22), control2: point(0.24, 0.04))
            context.fill(outline, with: .color(palette.primary.color.opacity(0.12)))
            let stroke = StrokeStyle(lineWidth: unit * 0.035, lineCap: .round, lineJoin: .round)
            context.stroke(outline, with: .color(palette.primary.color), style: stroke)
            var face = Path()
            for x in [0.34, 0.66] {
                if level == 5 {
                    face.move(to: point(x - 0.055, 0.43))
                    face.addQuadCurve(to: point(x + 0.055, 0.43), control: point(x, 0.32))
                } else {
                    face.move(to: point(x, 0.39)); face.addLine(to: point(x, 0.45))
                }
            }
            let curve: CGFloat = [0.48, 0.55, 0.65, 0.79, 0.88][level - 1]
            face.move(to: point(0.32, 0.65))
            face.addQuadCurve(to: point(0.68, 0.65), control: point(0.5, curve))
            if level == 1 {
                face.move(to: point(0.27, 0.31)); face.addLine(to: point(0.4, 0.27))
                face.move(to: point(0.6, 0.27)); face.addLine(to: point(0.73, 0.31))
            }
            context.stroke(face, with: .color(palette.text.color), style: stroke)
        }.accessibilityHidden(true)
    }
}
