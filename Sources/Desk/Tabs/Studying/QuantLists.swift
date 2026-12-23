import SwiftUI

// The quant plan's lists, each a block of its own: what he has to know, the tests, the projects, the firms, what to do
// with an offer, and the notes they come from.

/// What he has to know, closed until he opens a subject.
struct QuantKnow: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let subjects = store.d.quantSubjects
        if !subjects.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "What you have to know")
                ForEach(subjects) { subject in
                    QuantFold(id: "know \(subject.name)", title: subject.name, count: subject.know.count) {
                        VStack(alignment: .leading, spacing: t.sp8) {
                            ForEach(Array(subject.know.enumerated()), id: \.offset) { QuantText(text: $0.element) }
                        }
                        .padding(.bottom, t.sp16)
                    }
                }
            }
        }
    }
}

/// The tests: how each is taken, the bars to reach and his last score.
struct QuantTests: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        if let tests = d.quant?.tests, !tests.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Tests", subtitle: d.data.quantScores.isEmpty ? "No scores yet" : nil) {
                    if let log = Links.obsidian(vault: store.vaultName, file: VaultData.quantLogFile) {
                        Button("Open the test log") { Links.open(log) }.buttonStyle(.deskSecondary)
                    }
                }
                ForEach(tests) { row($0, d.data.quantScores[$0.id]) }
            }
        }
    }

    private func row(_ test: QuantPlan.Test, _ score: QuantScore?) -> some View {
        VStack(alignment: .leading, spacing: t.sp2) {
            HStack(spacing: t.sp12) {
                Text(verbatim: test.name).style(\.rowTitle, \.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let score {
                    HStack(alignment: .firstTextBaseline, spacing: t.sp4) {
                        Text(verbatim: "last").style(\.small, \.inkMuted)
                        Text(verbatim: score.text).style(\.rowFigure, \.ink)
                    }
                    .fixedSize()
                    .help(score.date.map { "On \(store.d.cal.weekdayDay($0))" } ?? "")
                }
                if let link = test.link { LinkButton(title: link.label, url: link.url) }
            }
            .frame(minHeight: t.sp32)
            if let how = test.how { QuantText(text: how, muted: true) }
            HStack(alignment: .top, spacing: t.sp12) {
                ForEach([("March", test.march), ("June", test.june), ("Ready", test.ready)], id: \.0) { name, bar in
                    if let bar {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: name).style(\.small, \.inkMuted)
                            QuantText(text: bar)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.top, t.sp4)
        }
        .padding(.vertical, t.sp10)
        .background(RowPlate())
    }
}

/// The projects he builds. A step has no tick of its own: it is done when all of its weekly items are.
struct QuantProjects: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        if let projects = d.quant?.projects, !projects.isEmpty {
            // The one he is on stands open.
            let current = projects.first { d.progress($0).done < $0.steps.count }?.id
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Quant projects")
                ForEach(projects) { project in
                    QuantFold(id: "project \(project.id)", title: project.name, under: project.dates, note: "\(d.progress(project).done) of \(Derived.plural(project.steps.count, "step"))", standing: project.id == current) {
                        about(project, d)
                    }
                }
            }
        }
    }

    private func about(_ project: QuantPlan.Project, _ d: Derived) -> some View {
        VStack(alignment: .leading, spacing: t.sp12) {
            if let pitch = project.pitch { Text(verbatim: pitch).style(\.body, \.ink).fixedSize(horizontal: false, vertical: true) }
            if let question = project.question { QuantText(text: question, muted: true) }
            VStack(alignment: .leading, spacing: t.sp8) {
                ForEach(Array(project.steps.enumerated()), id: \.element.id) { step($0.offset + 1, $0.element, done: d.isDone($0.element)) }
            }
            QuantFacts(facts: [("When to cut it", project.cut)], names: 96)
            QuantLinks(links: project.links)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, t.sp16)
    }

    private func step(_ number: Int, _ step: QuantPlan.Step, done: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Group {
                if done { Image(systemName: "checkmark").font(.system(size: t.symbolSmall, weight: .bold)).foregroundStyle(t.good) } else { Text(verbatim: String(number)).style(\.small, \.inkMuted) }
            }
            .frame(width: QuantRow.ticks, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: step.title).style(\.rowTitle, done ? \.inkMuted : \.ink).fixedSize(horizontal: false, vertical: true)
                if let when = step.doneWhen { QuantText(text: when, muted: true) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: done ? "Done" : "Not done"))
    }
}

/// The firms, in the waves he applies in.
struct QuantFirms: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var chosen = Derived.FirmFilter()

    var body: some View {
        let d = store.d
        if let all = d.quant?.firms, !all.isEmpty {
            let filter = d.valid(chosen), shown = d.quantFirms(filter), waves = Set(all.map(\.wave)).sorted { ($0 ?? .max) < ($1 ?? .max) }
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Firms", subtitle: shown.count == all.count ? String(all.count) : "\(shown.count) of \(all.count)") { menus(all, filter) }
                ForEach(waves, id: \.self) { wave in
                    let firms = shown.filter { $0.wave == wave }
                    QuantFold(id: "wave \(wave ?? 0)", title: wave.map { "Wave \($0)" } ?? "No wave yet", count: firms.count, standing: wave == waves.first) {
                        ForEach(firms) { QuantFirm(firm: $0) }
                    }
                }
            }
        }
    }

    private func menus(_ all: [QuantPlan.Firm], _ filter: Derived.FirmFilter) -> some View {
        HStack(spacing: t.sp16) {
            CountedMenu(items: [.init(id: String?.none, title: "All places")] + Set(all.flatMap(\.places)).sorted().map { .init(id: $0, title: $0) },
                        selection: Binding(get: { filter.place }, set: { chosen.place = $0 }))
            CountedMenu(items: [.init(id: Derived.FirmFilter.Visa.any, title: "Any visa"), .init(id: .free, title: "No visa needed"), .init(id: .needed, title: "Visa needed")], selection: $chosen.visa)
            // The lowest fit there is lets everything through, so it is "any".
            CountedMenu(items: [.init(id: 0, title: "Any fit")] + Set(all.compactMap(\.fit)).sorted().dropFirst().map { .init(id: $0, title: "Fit \($0) or more") },
                        selection: Binding(get: { filter.fit }, set: { chosen.fit = $0 }))
        }
    }
}

/// One firm. On a wide column its roles stand beside it, on a narrow one below.
private struct QuantFirm: View {
    @Environment(\.theme) private var t
    let firm: QuantPlan.Firm

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: t.sp16) {
                who.frame(width: 190, alignment: .leading)
                what.frame(maxWidth: .infinity, alignment: .leading)
                facts
            }
            .frame(minWidth: 740, idealWidth: 740, maxWidth: .infinity)
            HStack(alignment: .top, spacing: t.sp16) {
                VStack(alignment: .leading, spacing: t.sp4) { who; what }.frame(maxWidth: .infinity, alignment: .leading)
                facts
            }
        }
        .padding(.vertical, t.sp10)
        .background(RowPlate())
        .accessibilityElement(children: .contain)
    }

    private var who: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: firm.name).style(\.rowTitle, \.ink).fixedSize(horizontal: false, vertical: true)
            if !firm.places.isEmpty { QuantText(text: firm.places.joined(separator: ", "), muted: true) }
        }
    }

    private var what: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let roles = firm.roles { QuantText(text: roles) }
            if let note = firm.note { QuantText(text: note, muted: true) }
        }
    }

    private var facts: some View {
        HStack(alignment: .top, spacing: t.sp12) {
            VStack(alignment: .leading, spacing: 0) {
                if let when = firm.when { QuantText(text: when) }
                if let visa = firm.visaText { QuantText(text: visa, muted: true) }
            }
            .frame(width: 128, alignment: .leading)
            Text(verbatim: firm.fit.map { "Fit \($0)" } ?? "").style(\.small, \.inkMuted).frame(width: 34, alignment: .leading)
            LinkButton(title: "Open", url: firm.link).accessibilityLabel(Text(verbatim: "Open \(firm.name)")).frame(width: 58, alignment: .trailing)
        }
    }
}

/// What to do when someone says yes.
struct QuantOffers: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        if let offers = store.d.quant?.offers, !offers.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "If someone says yes")
                ForEach(offers) { offer in
                    QuantFold(id: "offer \(offer.title)", title: offer.title) { QuantText(text: offer.text).padding(.bottom, t.sp16) }
                }
            }
        }
    }
}

/// The notes of the plan's folder, each a button that opens it in Obsidian.
struct QuantNotes: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let notes = store.d.quantNotes
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: t.sp12) {
                SectionHeader(title: "Notes", subtitle: "open in Obsidian")
                WrappingRow(spacing: t.sp6) {
                    ForEach(notes, id: \.path) { LinkButton(title: $0.title, url: Links.obsidian(vault: store.vaultName, file: $0.path)) }
                }
            }
        }
    }
}

/// A line of the plan in small type, as long as it needs to be.
struct QuantText: View {
    let text: String
    var muted = false

    var body: some View {
        Text(verbatim: text).style(\.small, muted ? \.inkMuted : \.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }
}
