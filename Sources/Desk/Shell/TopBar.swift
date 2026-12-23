import SwiftUI

/// The bar across the top of the window: the lights, the tabs over the gauge, then the last run and three buttons.
struct TopBar: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        BarLayout(start: t.barLights + 3 * t.lightSize + 2 * t.lightGap + t.sp16, end: t.sp12, gap: t.sp12) {
            TabBar()
            BarTools()
        }
        .frame(height: t.barHeight)
        .overlay(alignment: .leading) {
            // The real traffic lights are window chrome; offscreen snapshots draw stand-ins.
            if store.isSnapshot {
                HStack(spacing: t.lightGap) {
                    ForEach(Array(t.lights.enumerated()), id: \.offset) { _, color in Circle().fill(color).frame(width: t.lightSize, height: t.lightSize) }
                }
                .padding(.leading, t.barLights)
                .accessibilityHidden(true)
            }
        }
    }
}

/// The tabs in the middle of the window, over the gauge, as long as nothing is in their way.
/// The tools get what is left and choose their own size for it.
private struct BarLayout: Layout {
    let start: CGFloat
    let end: CGFloat
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        // The tabs get what the tools leave at their smallest, and put the last ones in a menu when that is not enough.
        let least = subviews[1].sizeThatFits(ProposedViewSize(width: 0, height: bounds.height)).width
        let space = ProposedViewSize(width: max(0, bounds.width - start - gap - end - least), height: bounds.height)
        let tabs = subviews[0].sizeThatFits(space)
        let room = ProposedViewSize(width: max(0, bounds.width - start - tabs.width - gap - end), height: bounds.height)
        let tools = subviews[1].sizeThatFits(room)
        let last = bounds.maxX - end - tools.width
        subviews[0].place(at: CGPoint(x: max(bounds.minX + start, min(bounds.midX - tabs.width / 2, last - gap - tabs.width)), y: bounds.midY), anchor: .leading, proposal: space)
        subviews[1].place(at: CGPoint(x: last, y: bounds.midY), anchor: .leading, proposal: room)
    }
}

/// The last run, then search, sync and Customise.
private struct BarTools: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var synced = false

    var body: some View {
        // In a narrow window the last run is only its time.
        ViewThatFits(in: .horizontal) {
            tools(short: false)
            tools(short: true)
        }
        .task(id: store.syncing) {
            // Finished without a problem: a tick for a moment. A failure shows the banner instead.
            guard !store.syncing, store.syncedByHand, store.banner == nil else { return }
            synced = true
            try? await Task.sleep(for: .seconds(t.doneStays))
            synced = false
        }
    }

    private func tools(short: Bool) -> some View {
        HStack(spacing: 0) {
            if store.mode == .demo {
                Text(verbatim: "Demo").style(\.smallStrong, \.inkMuted).padding(.trailing, t.sp10).help("Invented data. Nothing is written to disk.")
            }
            RunLamp(short: short).padding(.trailing, t.sp6)
            IconButton(symbol: "magnifyingglass", label: "Search (⌘F)") { store.search() }
            IconButton(symbol: "arrow.triangle.2.circlepath", label: "Sync now (⌘R)",
                       progress: store.syncing ? .busy : synced ? .done : .idle) { store.syncNow() }
            IconButton(symbol: "slider.horizontal.3", label: "Customise (⌘K)") { store.showCustomise.toggle() }
        }
        .fixedSize()
    }
}

/// When the nightly run last worked, with a warning lamp only when it is late, was made by hand or something is out of step.
/// A click says the rest
/// (the run, the last sync, the vault) and offers another run.
private struct RunLamp: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var open = false
    @State private var hovering = false
    let short: Bool

    var body: some View {
        let status = store.d.runStatus, drift = store.outOfStep.count
        let level = status.level == .green && drift > 0 ? .amber : status.level
        let word = drift > 0 ? "\(Derived.plural(drift, "thing")) out of step" : status.level.word
        Button { open.toggle() } label: {
            HStack(spacing: t.sp6) {
                if level != .green { Circle().fill(t.fill(level.accent)).frame(width: t.dot, height: t.dot) }
                Text(verbatim: status.lastRunText.map { short ? $0 : "Ran \($0)" } ?? "No run yet").style(\.small, hovering ? \.ink : \.inkMuted)
            }
            .padding(.horizontal, t.sp6)
            .frame(height: t.iconButton)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(Text(verbatim: "\(word): \(status.lastRunText.map { "last run \($0)" } ?? "no run yet")"))
        .accessibilityLabel(Text(verbatim: "\(status.lastRunText.map { "Last run \($0)" } ?? "No run yet"), \(word)"))
        .popover(isPresented: $open, arrowEdge: .bottom) { details(status).environment(\.theme, t) }
    }

    private func details(_ status: Derived.RunStatus) -> some View {
        let page = Links.web(store.data.settings.links.runNow)
        return VStack(alignment: .leading, spacing: t.sp8) {
            line("Last run", status.lastRunText.map { "\($0), \(status.level.word)" } ?? "None yet")
            line("Synced", store.lastSync.map { store.cal.time($0) } ?? "Not yet")
            line("In step", store.outOfStep.isEmpty ? "Yes" : "\(Derived.plural(store.outOfStep.count, "thing")) to look at")
            line("Vault", store.vaultName)
            HStack(spacing: t.sp8) {
                Button("Open System") {
                    open = false
                    store.show(.system)
                }
                // The run is started on its own page, in the browser.
                Button("Run again…") { Links.open(page) }.disabled(page == nil).help("Opens the run's page in the browser")
            }
            .buttonStyle(.deskSecondary)
            .padding(.top, t.sp4)
            if page == nil {
                Text(verbatim: "“Run again” needs a link: run_now in desk/settings.json.").style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(t.sp16)
        .frame(width: t.inspectorWidth * 0.7, alignment: .leading)
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack(spacing: t.sp16) {
            Text(verbatim: title).style(\.small, \.inkMuted)
            Spacer(minLength: 0)
            Text(verbatim: value).style(\.smallStrong, \.ink)
        }
    }
}

extension Derived.RunLevel {
    var accent: Accent {
        switch self {
        case .green: .good
        case .amber: .caution
        case .red: .alert
        }
    }
}

/// Search (⌘F): a panel over the page with one large field, its scopes and what it finds.
/// The arrows choose, Return opens, Esc closes.
struct SearchPanel: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @FocusState private var focused: Bool
    @State private var chosen = 0
    /// The question the Mac's language model is on, or was, and what it made of it.
    @State private var asked: (question: String, line: String?)?
    @State private var thinking = false

    private var task: QuickTask? { QuickTask(store.query, store.d) }
    private var ask: Ask? {
        Ask(store.query, in: store.d) ?? (asked?.question == store.query ? asked?.line.flatMap { Ask($0, in: store.d, said: store.query) } : nil)
    }
    /// A free question the rules cannot read, on a Mac with a language model.
    private var canAskModel: Bool { store.query.split(separator: " ").count > 2 && asked?.question != store.query && AskModel.isAvailable }

    var body: some View {
        @Bindable var store = store
        let all = store.hits, hits = Array(all.prefix(t.listRows + 2))
        ZStack(alignment: .top) {
            // The page steps back while the panel is open; a click on it closes the panel.
            t.canvas.opacity(t.captionOpacity).contentShape(Rectangle()).onTapGesture(perform: close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: t.sp12) {
                HStack(spacing: t.sp12) {
                    Image(systemName: "magnifyingglass").font(.system(size: t.symbol + t.sp2, weight: .medium)).foregroundStyle(t.inkMuted).accessibilityHidden(true)
                    field(hits)
                }
                CountedTabs(items: Derived.SearchScope.allCases.map { .init(id: $0, title: $0.rawValue) }, selection: $store.searchScope)
                    .padding(.leading, -t.sp10)
                if store.query.isEmpty { examples } else { results(hits, more: all.count - hits.count) }
            }
            .padding(t.sp20)
            .frame(width: t.searchPanel, alignment: .leading)
            .raisedPanel(shadow: true)
            .padding(.top, t.barHeight + t.margin)
        }
        .task(id: store.searchAsked) {
            // SwiftUI now and then drops the request while the page behind is still redrawing: ask until the field has it.
            for _ in 0..<20 where !focused {
                focused = true
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        .task(id: canAskModel && ask == nil && task == nil && store.hits.isEmpty) { if canAskModel, ask == nil, task == nil, store.hits.isEmpty { AskModel.warm() } }
        .onDisappear { store.returnKeys() }
        .onChange(of: store.query) { chosen = 0 }
        .onChange(of: store.searchScope) { chosen = 0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Search")
    }

    private func close() {
        store.query = ""
        store.showSearch = false
    }

    private func move(_ step: Int, in hits: [Derived.SearchHit]) -> KeyPress.Result {
        guard !hits.isEmpty else { return .ignored }
        chosen = min(hits.count - 1, max(0, chosen + step))
        return .handled
    }

    @ViewBuilder private func field(_ hits: [Derived.SearchHit]) -> some View {
        @Bindable var store = store
        let placeholder = "Find, ask, or add a task"
        if store.isSnapshot {
            Text(verbatim: store.query.isEmpty ? placeholder : store.query).font(t.searchField.font).foregroundStyle(store.query.isEmpty ? t.inkMuted : t.ink).lineLimit(1)
        } else {
            TextField(placeholder, text: $store.query)
                .textFieldStyle(.plain)
                .font(t.searchField.font)
                .foregroundStyle(t.ink)
                .focused($focused)
                .onKeyPress(.downArrow) { move(1, in: hits) }
                .onKeyPress(.upArrow) { move(-1, in: hits) }
                .onSubmit { submit(hits) }
                .onExitCommand(perform: close)
                .accessibilityLabel("Search")
        }
    }

    private func open(_ hit: Derived.SearchHit) {
        store.go(to: hit)
        store.showSearch = false
    }

    /// Return: the task, then the result that is chosen, then the question.
    private func submit(_ hits: [Derived.SearchHit]) {
        if let task {
            if store.addTask(task.title, due: task.due) { close() }
        } else if hits.indices.contains(chosen) {
            open(hits[chosen])
        } else if ask == nil, canAskModel, !thinking {
            let question = store.query
            thinking = true
            Task {
                let line = await AskModel.reword(question)
                asked = (question, line)
                thinking = false
            }
        }
    }

    /// With nothing typed yet: what this panel can do.
    private var examples: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(["Spent on food last month", "Hours taught in October", "Who has not paid", "Add call the lab tomorrow"], id: \.self) { line in
                ListRow(leading: .plain, title: line, action: { store.query = line }) { _ in EmptyView() }
            }
        }
        .padding(.horizontal, t.sp2)
    }

    private func results(_ hits: [Derived.SearchHit], more: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let task {
                ListRow(leading: .symbol("plus", .neutral), title: "Add “\(task.title)”", subtitle: task.due.map { "Due \(store.d.cal.format($0, "EEEE d MMMM"))" } ?? "No date", selected: true,
                        action: { submit(hits) }) { selected in Text(verbatim: "Return").style(\.small, selected ? \.onSelection : \.inkMuted) }
            } else if let ask, let answer = ask.answer(store.d) {
                // Another month rolls the digits; another question is another figure.
                AnswerView(answer: answer, readAs: Ask(store.query, in: store.d) == nil ? ask.readAs(store.d) : nil).id(answer.title)
            } else if hits.isEmpty {
                if thinking {
                    HStack(spacing: t.sp8) { ProgressView().controlSize(.small); Text(verbatim: "Reading the question on this Mac…").style(\.small, \.inkMuted) }.block()
                        .fixedSize(horizontal: false, vertical: true)
                } else if canAskModel {
                    ListRow(leading: .symbol("text.bubble", .neutral), title: "Ask this Mac", subtitle: "Apple's language model reads the question here, offline. Desk does the counting.", selected: true,
                            action: { submit(hits) }) { selected in Text(verbatim: "Return").style(\.small, selected ? \.onSelection : \.inkMuted) }
                } else {
                    EmptyState(line: "Nothing matches “\(store.query)”.", hint: "Desk can answer about money, lessons, training, sleep, invoices and deadlines.")
                }
            }
            ForEach(Array(hits.enumerated()), id: \.element.id) { index, hit in
                ListRow(leading: .plain, title: hit.title, subtitle: hit.subtitle, selected: index == chosen, action: { open(hit) }) { selected in
                    Text(verbatim: hit.kind).style(\.small, selected ? \.onSelection : \.inkMuted)
                }
            }
            if more > 0 { Text(verbatim: "+ \(more) more: keep typing").style(\.small, \.inkMuted).block() }
        }
        .padding(.horizontal, t.sp2)
    }
}

/// A banner for sync or write failures: never a silently stale view.
struct BannerView: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let message: String

    var body: some View {
        HStack(spacing: t.sp10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: t.symbol))
            Text(verbatim: message).style(\.smallStrong).lineLimit(2)
            Spacer()
            if store.bannerKind != .edit { Button("Retry") { store.syncNow() }.buttonStyle(.deskSecondary) }
            Button("Dismiss") { store.banner = nil }.buttonStyle(.deskSecondary)
        }
        .foregroundStyle(t.dark.panelText)
        .padding(.leading, t.sp16)
        .padding(.trailing, t.sp10)
        .padding(.vertical, t.sp8)
        .background(t.alertFill, in: RoundedRectangle(cornerRadius: t.radiusPanel))
        .environment(\.theme, t.dark)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "Problem: \(message)"))
    }
}
