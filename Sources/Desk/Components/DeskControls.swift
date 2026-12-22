import SwiftUI

// Controls that need the Store or Derived. The shared ones live in DeskKit.

/// "+ 2 more" under a list: shows the hidden rows when clicked.
struct MoreLine: View {
    @Environment(\.theme) private var t
    let phrases: [Derived.Phrase]
    var action: (() -> Void)?

    var body: some View {
        Button {
            action?()
        } label: {
            PhraseText(phrases: phrases, style: \.smallStrong)
                .padding(.vertical, t.sp12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { RowPlate() }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }
}

/// A sentence built by code: strong pieces in ink, the rest muted.
struct PhraseText: View {
    @Environment(\.theme) private var t
    let phrases: [Derived.Phrase]
    var style: KeyPath<Theme, TextStyle> = \.body

    var body: some View {
        phrases.reduce(Text(verbatim: "")) { text, phrase in
            text + Text(verbatim: phrase.text)
                .foregroundStyle(phrase.strong ? t.ink : t.inkMuted)
                .fontWeight(phrase.strong ? .semibold : nil)
        }
        .font(t[keyPath: style].font)
    }
}

/// A status chip that opens a menu of the board's own status words. Not editable: the chip alone.
struct StatusMenu: View {
    @Environment(Store.self) private var store
    let label: String
    let accent: Accent
    let words: [String]
    let editable: Bool
    var onAccent = false
    let set: (String) -> Void

    var body: some View {
        let chip = Chip(text: label, accent: accent, onAccent: onAccent)
        if store.isSnapshot || !editable {
            chip
        } else {
            Menu {
                ForEach(words, id: \.self) { word in
                    Button {
                        set(word)
                    } label: {
                        if word == label { Label(word, systemImage: "checkmark") } else { Text(word) }
                    }
                }
            } label: {
                chip
            }
            // The button style keeps the chip drawn as the menu's face; borderless would flatten it to text.
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Set the status")
            .accessibilityLabel(Text(verbatim: "Status: \(label). Change it"))
        }
    }
}

/// A line of a spec sheet: what it is and a note on the left, the figure on the right.
struct Readout: View {
    @Environment(\.theme) private var t
    let title: String
    var note: String?
    let value: [Figure.Part]
    /// 0…1: this much of the line at the foot is lit.
    var share: Double?
    var selected = false
    var lit = false
    var faded = false
    var action: (() -> Void)?

    var body: some View {
        ListRow(leading: .plain, title: title, subtitle: note, selected: selected, lit: lit, faded: faded, action: action) { selected in
            FigureText(parts: value).foregroundStyle(selected ? t.onSelection : faded ? t.inkMuted : t.ink)
        }
        .overlay(alignment: .bottom) {
            if let share {
                GeometryReader { proxy in
                    FilledIn(min(1, max(0, share))) { shown in Capsule().fill(t.ink).frame(width: proxy.size.width * shown, height: t.stroke) }
                }
                .frame(height: t.stroke)
            }
        }
    }
}

/// The deadlines after the one the gauge counts down to. A row and its mark on the gauge light up together.
struct LaterDeadlines: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let tab: Tab

    var body: some View {
        let d = store.d
        let dates = d.seasonDates(tab).filter { !$0.done }.dropFirst()
        VStack(alignment: .leading, spacing: t.listGap) {
            SectionHeader(title: "After that")
            if dates.isEmpty { EmptyState(line: "Nothing else with a deadline.") }
            ForEach(dates.prefix(t.listRows - 1)) { item in
                let days = d.cal.days(from: d.today, to: item.date)
                ListRow(leading: .plain, title: item.title, subtitle: item.detail, selected: store.selection == item.opens, lit: store.pointed == item.id,
                        action: { store.open(item.opens) }) { selected in
                    FigureText(parts: [.init(text: String(days)), .init(text: days == 1 ? "day" : "days", unit: true)], style: \.rowFigure)
                        .foregroundStyle(selected ? t.onSelection : t.ink)
                }
                .onHover { store.point(item.id, $0) }
            }
        }
    }
}

/// Columns over time, the current one in the needle's colour. The pointer reads a column out in the caption.
struct ColumnChart: View {
    struct Column: Identifiable {
        let id: String
        /// 0…1 of the tallest.
        let share: Double
        let value: String
        let name: String
        /// Under the name: the year, where one begins.
        var under: String?
        let current: Bool
        /// The column in words, for the caption and VoiceOver.
        let spoken: String
    }

    @Environment(\.theme) private var t
    @State private var pointed: String?
    let title: String
    let caption: String
    let columns: [Column]

    var body: some View {
        let lit = columns.first { $0.id == pointed }
        VStack(alignment: .leading, spacing: t.sp12) {
            SectionHeader(title: title) {
                Text(verbatim: lit?.spoken ?? caption).style(\.small, lit == nil ? \.inkMuted : \.ink).lineLimit(1)
            }
            let best = columns.map(\.share).max() ?? 0
            HStack(alignment: .bottom, spacing: t.sp4) {
                ForEach(columns) { column in
                    let bright = column.current || column.id == pointed
                    VStack(spacing: t.sp4) {
                        value(column, bright: bright, always: bright || column.share == best)
                        RoundedRectangle(cornerRadius: t.radiusSmall / 2)
                            .fill(column.current ? t.focus : t.ink.opacity(bright ? 1 : t.dimInk))
                            .frame(maxWidth: t.columnMax)
                            .frame(height: column.share > 0 ? max(t.sp2, column.share * t.chartHeight) : t.hairline)
                        Text(verbatim: column.name).style(\.micro, bright ? \.ink : \.inkMuted)
                        if columns.contains(where: { $0.under != nil }) {
                            // The year may be wider than its column.
                            Text(verbatim: " ").style(\.micro).overlay { Text(verbatim: column.under ?? "").style(\.micro, \.inkMuted).fixedSize() }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onHover { on in
                        if on { pointed = column.id } else if pointed == column.id { pointed = nil }
                    }
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: column.spoken))
                }
            }
        }
        .deskAnimation(pointed)
    }

    /// The amount over a column. Where the columns are too narrow for all of them, only the best one and this one have it.
    @ViewBuilder private func value(_ column: Column, bright: Bool, always: Bool) -> some View {
        let text = Text(verbatim: column.value).style(\.micro, bright ? \.ink : \.inkMuted)
        if always {
            Text(verbatim: " ").style(\.micro).overlay { text.fixedSize() }
        } else {
            ViewThatFits(in: .horizontal) {
                text.fixedSize()
                Text(verbatim: " ").style(\.micro)
            }
        }
    }
}

/// A switch in the theme's own colours. (The system's draws in the Mac's accent colour, which would be a second loud one.)
struct PlateSwitch: ToggleStyle {
    @Environment(\.theme) private var t

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            Capsule().fill(configuration.isOn ? t.ink : t.inkFaint)
                .frame(width: t.sp32 + t.sp2, height: t.sp20)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) { Circle().fill(t.canvas).padding(t.sp2) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .deskAnimation(configuration.isOn)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}
