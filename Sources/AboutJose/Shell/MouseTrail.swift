import SwiftUI
import DeskKit

/// Where the pointer has just been.
@MainActor
@Observable
final class PointerTrail {
    struct Point {
        let at: CGPoint
        let time: Date
    }

    @ObservationIgnored private(set) var points: [Point] = []
    /// Something is left to draw. The overlay runs only then.
    private(set) var awake = false

    func move(to at: CGPoint, now: Date = .now) {
        // After a pause the ribbon starts again where the pointer is, not where it was.
        points.removeAll { now.timeIntervalSince($0.time) > Theme.trailLife }
        points.append(Point(at: at, time: now))
        if !awake { awake = true }
    }

    func settle(now: Date) {
        guard awake, let last = points.last, now.timeIntervalSince(last.time) > Theme.trailLife else { return }
        points.removeAll()
        awake = false
    }
}

/// A ribbon of the palette's colours behind the pointer: thin and faint at its tail, gone in half a second.
struct MouseTrail: View {
    @Environment(\.theme) private var t
    @Environment(\.colorScheme) private var scheme
    let trail: PointerTrail

    var body: some View {
        if trail.awake {
            GeometryReader { frame in
            // The points are in the window's space; this canvas may start lower or higher than the view that read them.
            let origin = frame.frame(in: .global).origin
            TimelineView(.animation) { timeline in
                Canvas { context, _ in
                    context.translateBy(x: -origin.x, y: -origin.y)
                    if scheme == .dark { context.blendMode = .plusLighter }
                    let now = timeline.date
                    let points = trail.points.filter { now.timeIntervalSince($0.time) < Theme.trailLife }
                    guard points.count > 1 else { return }
                    let colours = [t.focus, t.caution, t.good, t.info].map { NSColor($0) }
                    var gap = 0.0
                    for index in 1..<points.count {
                        let (a, b, c) = (points[index - 1].at, points[index].at, points[min(index + 1, points.count - 1)].at)
                        // 1 at the pointer, 0 at the tail: how old this piece is decides both its colour and its weight.
                        let young = min(1 - now.timeIntervalSince(points[index].time) / Theme.trailLife, 1)
                        let colour = blend(colours, 1 - young)
                        // The glow: a soft disc every few points, however fast the pointer went.
                        let long = hypot(b.x - a.x, b.y - a.y), wide = t.trailGlow * young
                        while gap < long {
                            let at = CGPoint(x: a.x + (b.x - a.x) * gap / long, y: a.y + (b.y - a.y) * gap / long)
                            context.fill(Path(ellipseIn: CGRect(x: at.x - wide, y: at.y - wide, width: wide * 2, height: wide * 2)),
                                         with: .radialGradient(Gradient(colors: [colour.opacity(0.11 * young), colour.opacity(0)]), center: at, startRadius: 0, endRadius: wide))
                            gap += t.trailStep
                        }
                        gap -= long
                        let piece = Path { path in
                            path.move(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2))
                            path.addQuadCurve(to: CGPoint(x: (b.x + c.x) / 2, y: (b.y + c.y) / 2), control: b)
                        }
                        context.stroke(piece, with: .color(colour.opacity(0.85 * young)), lineWidth: t.trailWidth * young)
                    }
                }
                .onChange(of: timeline.date) { trail.settle(now: timeline.date) }
            }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// The colour at `share` of the way through the list.
    private func blend(_ colours: [NSColor], _ share: Double) -> Color {
        let place = min(max(share, 0), 0.999) * Double(colours.count - 1)
        let index = Int(place)
        return Color(nsColor: colours[index].blended(withFraction: place - Double(index), of: colours[index + 1]) ?? colours[index])
    }
}
