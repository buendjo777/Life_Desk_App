import SwiftUI

/// Today's three: one opening, one person, one step of an application, from the lists that wait.
/// The first button writes it where it belongs and brings the next one; Skip puts it off until tomorrow.
struct TodaysThree: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d, moves = store.moves, done = store.dayMoves.done.count
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "Today's three") {
                HStack(spacing: t.sp6) {
                    if done > 0 { Text(verbatim: "\(done) done").style(\.smallStrong, \.ink) }
                    if let pile = d.pile {
                        Text(verbatim: "\(pile.count) waiting, at three a day until \(d.cal.format(pile.done, "d MMMM"))").style(\.small, \.inkMuted).lineLimit(1)
                    }
                }
            }
            if moves.isEmpty { EmptyState(line: "Nothing waits in your lists.") }
            HStack(alignment: .top, spacing: t.gutter) {
                ForEach(moves) { move in MoveCard(move: move).transition(.opacity) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .deskAnimation(moves.map(\.id))
    }
}

private struct MoveCard: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let move: Derived.Move

    var body: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: t.sp12) {
                Button {
                    store.open(move.shows)
                } label: {
                    VStack(alignment: .leading, spacing: t.sp4) {
                        Text(verbatim: move.kind.rawValue).style(\.small, \.inkMuted)
                        Text(verbatim: move.title).style(\.cardTitle, \.ink).lineLimit(2)
                        if !move.detail.isEmpty { Text(verbatim: move.detail).style(\.small, \.inkMuted).lineLimit(2) }
                        Text(verbatim: move.why).style(\.smallStrong, \.ink).lineLimit(2).padding(.top, t.sp4)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open the details")
                Spacer(minLength: 0)
                HStack(spacing: t.sp8) {
                    Button(move.kind.done) { store.finish(move) }.buttonStyle(.deskSecondary)
                    Button("Skip") { store.skip(move) }.buttonStyle(.deskSecondary).help("Another one today, this one tomorrow")
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}
