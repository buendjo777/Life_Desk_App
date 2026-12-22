import SwiftUI

/// The sheet everything is drawn on: matte, lit a little from above. It never moves: the gauge is what moves.
struct Backdrop: View {
    @Environment(\.theme) private var t

    var body: some View {
        LinearGradient(colors: t.fieldStops, startPoint: .top, endPoint: .center)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
