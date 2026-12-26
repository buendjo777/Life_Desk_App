import SwiftUI

/// What tutoring earned this month so far, what is owed, and what came in this year.
struct MoneyCard: View {
    enum Kind: String { case month, owed, year }
    @Environment(Store.self) private var store
    let kind: Kind

    var body: some View {
        let d = store.d
        switch kind {
        case .month:
            Readout(title: "This month", note: Derived.plural(d.thisMonth.map(\.lessons).reduce(0, +), "lesson") + " so far", value: Derived.moneyParts(d.money(d.earnedThisMonth)))
        case .owed:
            let invoices = d.waitingForPayment.count + d.monthEnd.count
            Readout(title: "Owed", note: invoices == 0 ? "Nothing owed" : Derived.plural(invoices, "invoice"), value: Derived.moneyParts(d.money(d.owedAmount)))
        case .year:
            Readout(title: "Received in \(d.currentYear)", note: "\(d.money(d.toComeThisYear)) still to come", value: Derived.moneyParts(d.money(d.receivedThisYear)))
        }
    }
}

/// This month per student: hours and amount from the tutoring calendar.
struct TutoringMonthList: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "This month", subtitle: d.lessonsFromNote ? "From the Classes note, hours × rate"
                          : "From the \(d.data.settings.tutoringCalendar) calendar, hours × rate")
            if d.data.tutoring.students.isEmpty {
                EmptyState(line: "No students yet.", hint: d.data.hint(VaultData.studentsFile))
            }
            ForEach(d.thisMonth) { entry in
                let student = entry.student
                ListRow(leading: .initials(student.initials, .caution),
                        title: ([d.studentName(student.initials), student.subject].filter { !$0.isEmpty }).joined(separator: ", "),
                        subtitle: ([student.level, "\(d.money(student.rate))/h", student.paysBy.isEmpty ? "" : "pays by \(student.paysBy)"]
                            .filter { !$0.isEmpty }).joined(separator: ", "),
                        selected: store.selection == .student(entry.student.initials), action: { store.open(.student(entry.student.initials)) }) { selected in
                    Text(verbatim: "\(Derived.plural(entry.lessons, "lesson")), \(Derived.hoursText(entry.hours)) of \(Parse.number(entry.plannedHours))")
                        .style(\.small, selected ? \.onSelection : \.inkMuted)
                    Text(verbatim: d.money(entry.amount)).style(\.bodyStrong, selected ? \.onSelection : \.ink)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// One invoice and what to do with it.
private struct InvoiceRow<Actions: View>: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let payment: Payment
    let detail: String
    let reminder: Bool
    @ViewBuilder var actions: Actions

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.sp12) {
            HStack(spacing: t.sp10) {
                Badge(content: .initials(payment.initials))
                VStack(alignment: .leading, spacing: t.sp2) {
                    Text(verbatim: "\(d.studentName(payment.initials)), \(d.monthName(payment.month))").style(\.rowTitle, \.ink)
                    Text(verbatim: detail).style(\.small, \.inkMuted).lineLimit(1)
                }
                Spacer(minLength: 0)
                FigureText(parts: Derived.moneyParts(d.money(payment.amount)), style: \.rowFigure).foregroundStyle(t.ink)
            }
            HStack(spacing: t.sp8) { actions }
        }
        // The next row's line stands clear of the buttons.
        .padding(.bottom, t.isInstrument ? t.sp12 : 0)
        .block()
        // The message opens beside the invoice it is for.
        .detailsStandBeside([false, true].contains { store.inspector == .message(payment.id, reminder: reminder, merged: $0) })
    }
}

/// Waiting for payment: sent, unpaid rows, each with Write reminder.
struct WaitingPayments: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "Waiting for payment")
            if d.waitingForPayment.isEmpty { EmptyState(line: "Nobody owes anything.") }
            ForEach(d.waitingForPayment) { payment in
                InvoiceRow(payment: payment, detail: payment.sent.map { "Sent \(d.cal.shortDay($0)), \(d.ago($0))" } ?? "Sent", reminder: true) {
                    Button("Write reminder") { store.open(.message(payment.id, reminder: true)) }.buttonStyle(.deskPrimary)
                    Button("Mark paid") { store.markPaid(payment) }.buttonStyle(.deskSecondary)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Month end: a finished month not yet sent. Write message, then Mark sent. This month opens under it, for the families
/// Jose writes to before it is over.
struct MonthEnd: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "Month end")
            let month = d.monthName(d.currentMonth, pattern: "LLLL"), soFar = d.thisMonthSoFar
            if d.monthEnd.isEmpty {
                EmptyState(line: "Every finished month has been sent.", hint: soFar.isEmpty ? "\(month) appears here on the 1st." : nil)
            }
            ForEach(d.monthEnd) { row($0) }
            if !soFar.isEmpty {
                QuantFold(id: "tutoring.early.\(d.currentMonth)", title: "Send \(month) now",
                          under: "\(Derived.plural(soFar.count, "student")), \(d.money(soFar.map(\.amount).reduce(0, +))) so far") {
                    VStack(spacing: t.rowGap) { ForEach(soFar) { row($0) } }.padding(.top, t.sp4)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(_ payment: Payment) -> some View {
        InvoiceRow(payment: payment, detail: store.d.invoiceDetail(payment), reminder: false) {
            Button("Write message") { store.open(.message(payment.id, reminder: false)) }.buttonStyle(.deskPrimary)
            Button("Mark sent") { store.markSent([payment]) }.buttonStyle(.deskSecondary)
        }
    }
}

/// The payments table with status chips and Mark paid.
struct PaymentsTable: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    @State private var extra = 0

    var body: some View {
        let d = store.d
        let rows = d.paymentsTable
        let shown = min(rows.count, t.listRows - 1 + extra)
        VStack(alignment: .leading, spacing: t.rowGap) {
            SectionHeader(title: "Payments", subtitle: "Every month in the Classes note, local only, never committed")
            if rows.isEmpty { EmptyState(line: "No payments recorded yet.", hint: "Mark a month as sent to start the table.") }
            ForEach(rows.prefix(shown)) { payment in
                ListRow(leading: .initials(payment.initials, .caution), title: "\(d.studentName(payment.initials)), \(d.monthName(payment.month))",
                        subtitle: "\(Derived.plural(payment.lessons, "lesson")), \(Derived.hoursText(payment.hours))"
                            + (payment.paid.map { ", paid \(d.cal.shortDay($0))" } ?? payment.sent.map { ", sent \(d.cal.shortDay($0))" } ?? ""),
                        selected: store.selection == .student(payment.initials), action: { store.open(.student(payment.initials)) }) { selected in
                    Text(verbatim: d.money(payment.amount)).style(\.bodyStrong, selected ? \.onSelection : \.ink)
                    if payment.status == .sent {
                        Button("Mark paid") { store.markPaid(payment) }.buttonStyle(.deskSecondary)
                    }
                    Chip(text: payment.status.rawValue, accent: payment.status.accent, onAccent: selected)
                }
            }
            if rows.count > shown {
                MoreLine(phrases: [.init(text: "+ "), .init(text: String(rows.count - shown), strong: true),
                                   .init(text: rows.count - shown > 30 ? " earlier payments, show 30" : " earlier payments")]) { extra += 30 }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

extension Payment.Status {
    var accent: Accent {
        switch self {
        case .notSent: .neutral
        case .sent: .caution
        case .paid: .neutral
        }
    }
}

/// The rail: this week's lessons.
struct WeekLessons: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t

    var body: some View {
        let d = store.d
        let lessons = d.weekLessons
        VStack(alignment: .leading, spacing: t.listGap) {
            SectionHeader(title: "This week", subtitle: "\(Derived.plural(lessons.count, "lesson")), week \(d.cal.weekNumber(d.now))")
            if lessons.isEmpty {
                EmptyState(line: "No lessons this week.",
                           hint: d.data.tutoring.lessonDates.isEmpty ? "Lessons come from the \(d.data.settings.tutoringCalendar) calendar." : "Lessons come from the Classes note.")
            }
            ForEach(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
                // A day is named once.
                let first = index == 0 || !d.cal.isSameDay(lessons[index - 1].start, lesson.start)
                WeekRow(day: first ? d.cal.format(lesson.start, "EEE") : "", name: d.studentName(lesson.initials), detail: lesson.detail, past: lesson.past) {
                    store.open(.student(lesson.initials))
                }
            }
        }
    }
}

private struct WeekRow: View {
    @Environment(\.theme) private var t
    @State private var hovering = false
    let day: String
    let name: String
    let detail: String
    let past: Bool
    let open: () -> Void

    var body: some View {
        HStack(spacing: t.sp12) {
            Text(verbatim: day).style(\.smallStrong, \.inkMuted).frame(width: t.timeColumn, alignment: .leading)
            Text(verbatim: name).style(\.rowTitle, past && !hovering ? \.inkMuted : \.ink).lineLimit(1)
            Spacer(minLength: 0)
            Text(verbatim: detail).style(\.small, \.inkMuted).monospacedDigit().lineLimit(1)
        }
        .frame(height: t.sp32 + t.sp2)
        .background { RowPlate(hovering: hovering) }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: open)
        .accessibilityAction(.default, open)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A student in the inspector: initials only, the rate and the last lesson note.
struct StudentInspector: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let student: Student

    var body: some View {
        let d = store.d
        let notes = d.data.tutoring.notes[student.initials] ?? []
        let contact = d.data.tutoring.contacts[student.initials]
        InspectorTitle(text: ([d.studentName(student.initials), student.subject].filter { !$0.isEmpty }).joined(separator: ", "))
        InspectorField(label: "Rate", value: "\(d.money(student.rate))/h")
        if let history = d.studentHistory(student.initials) { InspectorField(label: "History", value: history) }
        // Details for the invoices; they stay in tutoring/ on this Mac.
        EditableField(label: "Parent", value: contact?.parent ?? "", prompt: "Who gets the WhatsApp") { store.updateContact(student.initials, parent: $0) }
        EditableField(label: "Phone", value: contact?.phone ?? "", prompt: "+34 600 000 000") { store.updateContact(student.initials, phone: $0) }
        EditableField(label: "Subject", value: student.subject, prompt: "Maths AA HL") { store.updateStudent(student.initials, subject: $0) }
        EditableField(label: "Level", value: student.level, prompt: "IB Diploma") { store.updateStudent(student.initials, level: $0) }
        EditableField(label: "Pays by", value: student.paysBy, prompt: "bank transfer") { store.updateStudent(student.initials, paysBy: $0) }
        if let note = notes.last {
            Text(verbatim: "Last note, \(d.cal.weekdayDay(note.date))").style(\.caption, \.inkMuted)
            Text(verbatim: note.text)
                .style(\.body, \.ink).lineSpacing(t.sp2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(t.sp12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(t.surface, in: RoundedRectangle(cornerRadius: t.radiusNav))
            if notes.count > 1 {
                Text(verbatim: "\(notes.count - 1) earlier \(notes.count == 2 ? "note" : "notes") in \(VaultData.notesFile(student.initials))").style(\.small, \.inkMuted)
            }
        } else {
            EmptyState(line: "No lesson notes yet.", hint: VaultData.notesFile(student.initials))
        }
        LinkButton(title: "Open notes in Obsidian", url: Links.obsidian(vault: store.vaultName, file: VaultData.notesFile(student.initials)), primary: true)
    }
}

/// The message to a parent, in the side panel: a box to edit, and Copy. Copy also keeps the wording for that student's next
/// one. When the student has not paid another month either, a switch asks for all of it in one message.
struct MessageInspector: View {
    @Environment(Store.self) private var store
    @Environment(\.theme) private var t
    let payment: Payment
    let reminder: Bool
    let merged: Bool
    @State private var text = ""
    @State private var copied = false
    /// After the first Copy: the sentences that stay out of the template.
    @State private var leftOut: [String]?
    @FocusState private var typing: Bool

    private var item: DeskItem { .message(payment.id, reminder: reminder, merged: merged) }

    var body: some View {
        let d = store.d, invoices = d.invoices(for: payment, merged: merged), others = d.otherInvoices(payment)
        InspectorTitle(text: "\(d.studentName(payment.initials)), \(d.monthNames(invoices)) \(invoices.last?.month.prefix(4) ?? "")")
        if !others.isEmpty { also(others) }
        box(d.tutoringMessage(for: payment, reminder: reminder, merged: merged) ?? "")
        HStack(spacing: t.sp8) {
            Button(copied ? "Copied" : "Copy") { copy() }
                .buttonStyle(.deskPrimary)
                .disabled(text.isEmpty && !store.isSnapshot)
            if invoices.contains(where: { $0.status == .notSent }) {
                Button("Mark sent") { store.markSent(invoices) }.buttonStyle(.deskSecondary)
            }
        }
        if let leftOut, !leftOut.isEmpty {
            Text(verbatim: "Only in this message: " + leftOut.map { "“\($0)”" }.joined(separator: " "))
                .style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
        }
        Text(verbatim: "Copy also keeps your wording for \(d.studentName(payment.initials).prefix { $0 != " " }), and for nobody else.")
            .style(\.small, \.inkMuted).fixedSize(horizontal: false, vertical: true)
    }

    /// The option to ask for the other unpaid months in the same message.
    private func also(_ others: [Payment]) -> some View {
        let d = store.d, title = "Include \(d.monthNames(others))"
        let sent = others.compactMap(\.sent).max().map { "sent \(d.cal.shortDay($0)), not paid" } ?? "not sent yet"
        return HStack(spacing: t.sp10) {
            VStack(alignment: .leading, spacing: t.sp2) {
                Text(verbatim: title).style(\.rowTitle, \.ink)
                Text(verbatim: "\(Derived.plural(others.map(\.lessons).reduce(0, +), "lesson")), \(d.money(others.map(\.amount).reduce(0, +))), \(sent)").style(\.small, \.inkMuted)
            }
            Spacer(minLength: 0)
            Toggle(isOn: Binding(get: { merged }, set: { store.open(.message(payment.id, reminder: reminder, merged: $0)) })) { EmptyView() }
                .toggleStyle(PlateSwitch()).labelsHidden()
                .accessibilityLabel(title)
        }
    }

    @ViewBuilder private func box(_ draft: String) -> some View {
        Group {
            if store.isSnapshot {
                // A text editor cannot be drawn offscreen.
                Text(verbatim: draft).style(\.body, \.ink).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextEditor(text: $text)
                    .font(t.body.font)
                    .foregroundStyle(t.ink)
                    .scrollContentBackground(.hidden)
                    .focused($typing)
                    .accessibilityLabel("Message")
                    .onAppear { text = store.messageText[item] ?? draft }
                    .onChange(of: text) { store.messageText[item] = text == draft ? nil : text }
            }
        }
        .padding(t.sp12)
        .frame(height: t.messageBox, alignment: .topLeading)
        .background(t.surface, in: RoundedRectangle(cornerRadius: t.radiusRow))
        .overlay(RoundedRectangle(cornerRadius: t.radiusRow).strokeBorder(typing ? t.focus : t.line, lineWidth: t.hairline))
    }

    private func copy() {
        Links.copy(text)
        leftOut = store.learnMessage(text, payment: payment, reminder: reminder, merged: merged)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(t.doneStays))
            copied = false
        }
    }
}
