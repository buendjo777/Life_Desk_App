import SwiftUI
import DeskKit

// Small things that respond to the reader, one kind per chapter: a map that lights up, a lens,
// cards that tilt, a timeline that knows today's date.

/// Each picture is read from disk once. A Desk screen takes about 20 MB, so only the last few are kept.
@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private let images = NSCache<NSURL, NSImage>()

    private init() { images.totalCostLimit = 160_000_000 }

    func image(_ url: URL) -> NSImage? {
        if let image = images.object(forKey: url as NSURL) { return image }
        guard let image = NSImage(contentsOf: url) else { return nil }
        let pixels = image.representations.first.map { $0.pixelsWide * $0.pixelsHigh } ?? 0
        images.setObject(image, forKey: url as NSURL, cost: pixels * 4)
        return image
    }
}

/// A card that leans towards the pointer, as if it were held by its centre.
private struct Tilt: ViewModifier {
    @Environment(\.theme) private var t
    @Environment(\.motionOn) private var motionOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lean = CGSize.zero
    @State private var size = CGSize.zero

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(Double(lean.width) * t.tiltDegrees), axis: (x: 0, y: 1, z: 0), perspective: t.carouselPerspective)
            .rotation3DEffect(.degrees(Double(-lean.height) * t.tiltDegrees), axis: (x: 1, y: 0, z: 0), perspective: t.carouselPerspective)
            .background(GeometryReader { proxy in Color.clear.onAppear { size = proxy.size }.onChange(of: proxy.size) { size = proxy.size } })
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard motionOn, !reduceMotion else { return }
                withAnimation(.spring(response: t.liftResponse, dampingFraction: t.liftDamping)) {
                    switch phase {
                    case .active(let point): lean = CGSize(width: point.x / max(size.width, 1) * 2 - 1, height: point.y / max(size.height, 1) * 2 - 1)
                    case .ended: lean = .zero
                    }
                }
            }
    }
}

extension View {
    func tilt() -> some View { modifier(Tilt()) }
}

/// The places Jose has lived, set out by their real latitude and longitude and joined in order.
/// The one the pointer is on (here or on its card) lights up.
struct CityMap: View {
    @Environment(\.theme) private var t
    let places: [Story.Opening.Place]
    @Binding var chosen: String?

    var body: some View {
        GeometryReader { proxy in
            let points = spots(in: proxy.size)
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.addLines(points)
                }
                .stroke(t.line, style: StrokeStyle(lineWidth: t.hairline, dash: [t.sp4, t.sp4]))
                ForEach(Array(places.enumerated()), id: \.offset) { index, place in
                    let on = chosen == place.place
                    HStack(spacing: t.sp6) {
                        Circle().fill(on ? t.focus : t.inkMuted)
                            .frame(width: t.mapDot, height: t.mapDot)
                            .background(Circle().fill(t.focus.opacity(on ? t.tintOpacity : 0)).frame(width: t.mapDot * 3, height: t.mapDot * 3))
                        Text(verbatim: place.place).style(\.small, on ? \.ink : \.inkMuted).fixedSize()
                    }
                    .frame(height: t.mapDot)
                    .offset(x: points[index].x - t.mapDot / 2, y: points[index].y - t.mapDot / 2)
                    .onHover { chosen = $0 ? place.place : chosen == place.place ? nil : chosen }
                }
            }
        }
        .frame(width: t.mapSize.width, height: t.mapSize.height)
        .deskAnimation(chosen)
        .accessibilityHidden(true)
    }

    /// Longitude across, latitude up, scaled to fill the frame with room for the labels.
    private func spots(in size: CGSize) -> [CGPoint] {
        let lons = places.map(\.lon), lats = places.map(\.lat)
        guard let west = lons.min(), let east = lons.max(), let south = lats.min(), let north = lats.max() else { return [] }
        let width = size.width - t.mapPad * 3, height = size.height - t.mapPad
        return places.map { place in
            CGPoint(x: t.mapPad / 2 + (place.lon - west) / max(east - west, 0.01) * width,
                    y: t.mapPad / 2 + (north - place.lat) / max(north - south, 0.01) * height)
        }
    }
}

/// The months ahead as one bar: what is planned, and a marker for today.
struct PlanTimeline: View {
    @Environment(\.theme) private var t
    let timeline: Story.Next.Timeline
    let today: Date

    /// "2026-12" as months since year 0.
    private func month(_ text: String) -> Double? {
        let parts = text.split(separator: "-").compactMap { Double($0) }
        return parts.count == 2 ? parts[0] * 12 + parts[1] - 1 : nil
    }

    var body: some View {
        let start = month(timeline.from) ?? 0
        let end = max(month(timeline.to) ?? 1, start + 1)
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: today)
        let now = Double(parts.year ?? 0) * 12 + Double((parts.month ?? 1) - 1) + Double((parts.day ?? 1) - 1) / 30
        GeometryReader { proxy in
            let scale = proxy.size.width / (end - start)
            ZStack(alignment: .topLeading) {
                Capsule().fill(t.line).frame(height: t.timelineBar).offset(y: t.sp20)
                // Today's line goes behind the bars, so it never crosses a word.
                if now >= start && now <= end {
                    VStack(spacing: t.sp2) {
                        Text(verbatim: timeline.today).style(\.caption, \.ink).fixedSize()
                        Rectangle().fill(t.ink).frame(width: t.stroke, height: t.timelineBar + t.sp16)
                    }
                    .frame(width: t.sp32 + t.sp32)
                    .offset(x: (now - start) * scale - t.sp32, y: -t.sp4)
                }
                ForEach(timeline.spans, id: \.self) { span in
                    let from = ((month(span.from) ?? start) - start) * scale
                    let to = ((month(span.to) ?? end) - start) * scale
                    Capsule()
                        .fill(LinearGradient(colors: [t.focus, span.open == true ? t.focus.opacity(0) : t.focus], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(to - from - t.sp2, 0), height: t.timelineBar)
                        .overlay(alignment: .leading) {
                            Text(verbatim: span.label).style(\.chip, \.onFocus).padding(.leading, t.sp10).lineLimit(1)
                        }
                        .offset(x: from, y: t.sp20)
                }
            }
        }
        .frame(height: t.timelineHeight)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: timeline.spans.map(\.label).joined(separator: ", ")))
    }
}
