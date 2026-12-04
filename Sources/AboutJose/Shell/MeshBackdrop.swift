import SwiftUI
import DeskKit

/// The moving backdrop (macOS 15 and later): the field's own gradient under a 3 × 3 mesh of the palette's colours that drifts slowly.
/// The tide still works as in `BackdropField`: the warm row along the foot rises and brightens as the reader goes on.
/// StoryBackdrop uses it only while things may move; snapshots, Reduce Motion and macOS 14 keep `BackdropField`.
@available(macOS 15, *)
struct MeshBackdrop: View, Animatable {
    @Environment(\.theme) private var t
    var tide: Double
    let paused: Bool
    /// How long the field has drifted, and since when it is drifting again, so a pause never makes it jump.
    @State private var drifted = 0.0
    @State private var since: Date?

    var animatableData: Double {
        get { tide }
        set { tide = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / t.backdropFPS, paused: paused)) { timeline in
            let time = (drifted + (since.map { max(timeline.date.timeIntervalSince($0), 0) } ?? 0)) * t.drift
            ZStack {
                LinearGradient(colors: t.fieldStops, startPoint: .top, endPoint: .bottom)
                MeshGradient(width: 3, height: 3, points: points(time), colors: colors, smoothsColors: true)
            }
        }
        .onChange(of: paused, initial: true) {
            if let since { drifted += max(Date.now.timeIntervalSince(since), 0) }
            since = paused ? nil : .now
        }
    }

    /// Edges stay on the edges; the middle row rises with the tide. Each point on its own slow period, so the field never repeats exactly.
    private func points(_ time: Double) -> [SIMD2<Float>] {
        let middle = 0.58 - 0.22 * tide
        let p: [(Double, Double)] = [
            (0, 0), (0.5 + 0.08 * sin(time * 0.11), 0), (1, 0),
            (0, middle + 0.05 * sin(time * 0.09)), (0.5 + 0.1 * cos(time * 0.07), middle + 0.06 * sin(time * 0.13)), (1, middle + 0.05 * cos(time * 0.10)),
            (0, 1), (0.54 + 0.06 * sin(time * 0.05), 1), (1, 1),
        ]
        return p.map { SIMD2(Float($0.0), Float($0.1)) }
    }

    /// Cool light from the top, warm from the top right, and the tide along the foot. Transparent points take their neighbour's hue.
    private var colors: [Color] {
        let cool = t.auroraCool, warm = t.auroraWarm, low = t.tide(tide), core = t.tideCore(tide)
        return [
            cool.opacity(0), cool, warm,
            cool.opacity(0.18), low.opacity(0.35 * tide), warm.opacity(0),
            low, core, low,
        ]
    }
}
