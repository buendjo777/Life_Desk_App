import Foundation

/// Values behind the Tutoring tab. Everything here uses initials; names and phone numbers
/// are read only when a WhatsApp message is built for Jose to send himself.
extension Derived {
    var currentMonth: String { cal.monthKey(now) }

    /// "405 €", "13.5 h".
    func money(_ amount: Double) -> String {
        "\(Parse.number((amount * 100).rounded() / 100)) \(data.settings.currency == "EUR" ? "€" : data.settings.currency)"
    }

    static func hoursText(_ hours: Double) -> String { "\(Parse.number(hours)) h" }

    /// "2026-10" → "October 2026", or "octubre" in the tutoring locale for messages.
    func monthName(_ key: String, pattern: String = "LLLL yyyy", locale: String = "en_GB") -> String {
        guard let date = Parse.day(key + "-01", cal) else { return key }
        return cal.format(date, pattern, locale: locale)
    }

    var tutoringEvents: [CalEvent] { data.events.filter(isTutoring).sorted { $0.start < $1.start } }

    struct StudentMonth: Identifiable {
        let student: Student
        /// Lessons that have already happened.
        let lessons: Int
        let hours: Double
        let amount: Double
        /// Everything in the calendar for the month, including lessons still to come.
        let plannedHours: Double
        var id: String { student.id }
    }

    /// True once Desk has read the Classes note into `tutoring/lessons.csv`: the note is then the record.
    var lessonsFromNote: Bool { !data.tutoring.lessons.isEmpty }

    /// Hours and amount per student for a month. From the Classes note when Desk has read it, with the
    /// tutoring calendar adding only lessons still to come; otherwise from the calendar (event titles are initials).
    func tutoringMonth(_ key: String) -> [StudentMonth] {
        let events = tutoringEvents.filter { cal.monthKey($0.start) == key }
        let rows = data.tutoring.lessons.filter { $0.month == key }
        return data.tutoring.students.map { student in
            let mine = events.filter { $0.title.trimmingCharacters(in: .whitespaces) == student.initials }
            let done = mine.filter { $0.end <= now }
            // Two decimals: 100 minutes are 1.67 h, on screen and in the message to the family.
            func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
            func hours(_ list: [CalEvent]) -> Double { list.map { $0.end.timeIntervalSince($0.start) / 3600 }.reduce(0, +) }
            guard lessonsFromNote else {
                return StudentMonth(student: student, lessons: done.count, hours: rounded(hours(done)),
                                    amount: rounded(hours(done) * student.rate), plannedHours: rounded(hours(mine)))
            }
            let row = rows.first { $0.initials == student.initials }
            let taught = row?.hours ?? 0
            return StudentMonth(student: student, lessons: row?.lessons ?? 0, hours: taught,
                                amount: row?.amount ?? taught * (row?.rate ?? student.rate),
                                plannedHours: rounded(taught + hours(mine.filter { $0.end > now })))
        }
    }

    var thisMonth: [StudentMonth] { tutoringMonth(currentMonth) }

    /// Every invoice: this term's (`payments.csv`) and the archive's, this term's copy first.
    var allPayments: [Payment] {
        let term = Set(data.tutoring.payments.map(\.id))
        return data.tutoring.payments + data.tutoring.archive.filter { !term.contains($0.id) }
    }

    /// A student's name as the Classes note writes it ("Lucas Moreno"), else the contact's first name, else the initials.
    func studentName(_ initials: String) -> String {
        var best = ""
        for row in data.tutoring.lessons where row.initials == initials && row.student.count > best.count { best = row.student }
        if !best.isEmpty { return best }
        if let name = data.tutoring.contacts[initials]?.student, !name.isEmpty { return name }
        return initials
    }

    /// Earned so far this month, from the Classes note (or the calendar).
    var earnedThisMonth: Double { thisMonth.map(\.amount).reduce(0, +) }

    /// Paid invoices for this year's months, counted by the invoice's month rather than the day it was paid:
    /// imported months count as paid on their last day.
    var receivedThisYear: Double {
        allPayments.filter { $0.paid != nil && $0.month.hasPrefix(currentYear) }.map(\.amount).reduce(0, +)
    }

    /// What finished months still owe: invoices sent and not paid, and months not yet sent.
    var owedAmount: Double { pendingAmount + monthEnd.map(\.amount).reduce(0, +) }

    /// Still to come this year: what is owed, plus this month so far where no message has asked for it yet.
    var toComeThisYear: Double { owedAmount + thisMonthSoFar.map(\.amount).reduce(0, +) }

    /// What messages have asked for this month already, paid or not.
    var askedThisMonth: Double { allPayments.filter { $0.month == currentMonth && $0.status != .notSent }.map(\.amount).reduce(0, +) }

    /// Sent and not yet paid, oldest first.
    var waitingForPayment: [Payment] {
        allPayments.filter { $0.status == .sent }.sorted { ($0.sent ?? now) < ($1.sent ?? now) }
    }

    var pendingAmount: Double { waitingForPayment.map(\.amount).reduce(0, +) }

    /// "today", "yesterday", "9 days ago".
    func ago(_ date: Date) -> String {
        let days = cal.days(from: date, to: today)
        return days <= 0 ? "today" : days == 1 ? "yesterday" : "\(days) days ago"
    }

    /// Finished months not yet sent: a row without a sent date, or, without the Classes note, calendar lessons
    /// with no row at all. (Desk writes a row for every finished month in the note.)
    var monthEnd: [Payment] {
        let known = Set(allPayments.map(\.id))
        var result = allPayments.filter { $0.status == .notSent && $0.month < currentMonth }
        let months = lessonsFromNote ? [] : Set(tutoringEvents.map { cal.monthKey($0.start) }).filter { $0 < currentMonth }
        for month in months.sorted() {
            for entry in tutoringMonth(month) where entry.lessons > 0 {
                let id = "\(month)-\(entry.student.initials)"
                if !known.contains(id) {
                    result.append(Payment(month: month, initials: entry.student.initials, lessons: entry.lessons,
                                          hours: entry.hours, amount: entry.amount, sent: nil, paid: nil))
                }
            }
        }
        // With the note: the month that just ended, until Desk's next import writes its rows.
        if lessonsFromNote, let first = Parse.day(currentMonth + "-01", cal) {
            let previous = cal.monthKey(cal.add(months: -1, to: first))
            for row in data.tutoring.lessons where row.month == previous {
                guard let student = student(row.initials), !known.contains("\(row.month)-\(row.initials)") else { continue }
                result.append(Payment(month: row.month, initials: row.initials, lessons: row.lessons, hours: row.hours,
                                      amount: row.amount ?? row.hours * student.rate, sent: nil, paid: nil))
            }
        }
        // Lessons given after a message that went out before the month was over.
        for early in allPayments where early.month < currentMonth && early.part == 1 && early.wentEarly(cal) {
            if let entry = tutoringMonth(early.month).first(where: { $0.student.initials == early.initials }), let rest = unasked(early.month, entry) { result.append(rest) }
        }
        return result.sorted { ($0.month, $0.initials) < ($1.month, $1.initials) }
    }

    /// This month's lessons so far that no message has asked for: Jose may send these before the month is over.
    var thisMonthSoFar: [Payment] { thisMonth.compactMap { unasked(currentMonth, $0) } }

    /// A student's month less what messages have asked for already; `nil` when nothing is left.
    private func unasked(_ month: String, _ entry: StudentMonth) -> Payment? {
        let asked = allPayments.filter { $0.month == month && $0.initials == entry.student.initials && $0.status != .notSent }
        func left(_ all: Double, _ of: (Payment) -> Double) -> Double { max(0, ((all - asked.map(of).reduce(0, +)) * 100).rounded() / 100) }
        let rest = Payment(month: month, initials: entry.student.initials, lessons: max(0, entry.lessons - asked.map(\.lessons).reduce(0, +)),
                           hours: left(entry.hours, \.hours), amount: left(entry.amount, \.amount), part: (asked.map(\.part).max() ?? 0) + 1)
        return rest.amount > 0 ? rest : nil
    }

    /// What the message about `payment` asks for: that invoice, or everything the student has not paid yet, this month so far included.
    func invoices(for payment: Payment, merged: Bool) -> [Payment] {
        merged ? ([payment] + otherInvoices(payment)).sorted { ($0.month, $0.part) < ($1.month, $1.part) } : [payment]
    }

    /// The student's other unpaid invoices, oldest first.
    func otherInvoices(_ payment: Payment) -> [Payment] {
        (waitingForPayment + monthEnd + thisMonthSoFar).filter { $0.initials == payment.initials && $0.id != payment.id }
            .sorted { ($0.month, $0.part) < ($1.month, $1.part) }
    }

    /// "November", "November and December".
    func monthNames(_ payments: [Payment], locale: String = "en_GB") -> String {
        let names = Set(payments.map(\.month)).sorted().map { monthName($0, pattern: "LLLL", locale: locale) }
        let and = ["es": "y", "fr": "et", "de": "und"][String(locale.prefix(2))] ?? "and"
        return names.count < 2 ? names.first ?? "" : names.dropLast().joined(separator: ", ") + " \(and) " + (names.last ?? "")
    }

    /// "2 lessons, 2 h", and for a month that is not over what is still planned.
    func invoiceDetail(_ payment: Payment) -> String {
        let given = "\(Self.plural(payment.lessons, "lesson")), \(Self.hoursText(payment.hours))"
        if payment.part > 1 { return "\(given) since your last message" }
        guard payment.month == currentMonth, let entry = thisMonth.first(where: { $0.student.initials == payment.initials }) else { return given }
        let planned = ((entry.plannedHours - entry.hours) * 100).rounded() / 100
        return "\(given) so far" + (planned > 0 ? ", \(Self.hoursText(planned)) planned" : "")
    }

    /// Newest month first, the archive included.
    var paymentsTable: [Payment] {
        allPayments.sorted { ($0.month, $1.initials) > ($1.month, $0.initials) }
    }

    /// A student's lessons and earnings across every month in the note: "Since Sep 2025 · 34 lessons · 1700 €".
    func studentHistory(_ initials: String) -> String? {
        let rows = data.tutoring.lessons.filter { $0.initials == initials }
        guard let first = rows.map(\.month).min() else { return nil }
        return "Since \(monthName(first, pattern: "MMM yyyy")), \(Self.plural(rows.map(\.lessons).reduce(0, +), "lesson")), \(money(rows.compactMap(\.amount).reduce(0, +)))"
    }

    func student(_ initials: String) -> Student? { data.tutoring.students.first { $0.initials == initials } }

    /// What a student's message starts from: their own wording, or the general message until Jose has written to that
    /// family once. The path is always their own. A message about several months has its own wording too; the first one is
    /// made from the one for a single month.
    func messageTemplate(_ initials: String, reminder: Bool, months: Int = 1) -> (path: String, text: String, own: Bool) {
        let path = VaultData.messageFile(initials, reminder: reminder, months: months)
        if let text = data.tutoring.ownTemplates[path] { return (path, text, true) }
        if months > 1 {
            let one = messageTemplate(initials, reminder: reminder)
            return (path, one.text.isEmpty ? "" : MessageTemplate.spread(one.text, over: months), one.own)
        }
        return (path, reminder ? data.tutoring.reminderTemplate : data.tutoring.template, false)
    }

    /// The template of the message about these invoices, and what goes in it. Lessons given after an early message count with their month.
    private func message(_ invoices: [Payment], reminder: Bool) -> (template: (path: String, text: String, own: Bool), values: MessageTemplate.Values) {
        let months = Dictionary(grouping: invoices, by: \.month).sorted { $0.key < $1.key }.map(\.value), initials = invoices[0].initials
        let template = messageTemplate(initials, reminder: reminder, months: months.count)
        // A student's own wording writes the month in its own language.
        let language = template.own ? MessageTemplate.language(template.text) : nil
        let locales = [language ?? data.settings.tutoringLocale, data.settings.tutoringLocale, "en_GB", "es_ES", "fr_FR", "de_DE"]
        func part(_ list: [Payment]) -> MessageTemplate.Values.Part {
            .init(months: locales.map { monthNames(list, locale: $0) }, lessons: list.map(\.lessons).reduce(0, +),
                  hours: list.map(\.hours).reduce(0, +), amount: (list.map(\.amount).reduce(0, +) * 100).rounded() / 100)
        }
        let contact = data.tutoring.contacts[initials], all = part(invoices)
        let known = contact?.student.trimmingCharacters(in: .whitespaces) ?? ""
        return (template, .init(parent: contact?.parent.trimmingCharacters(in: .whitespaces) ?? "",
                                student: known.isEmpty ? String(studentName(initials).prefix { $0 != " " }) : known,
                                months: all.months, lessons: all.lessons, hours: all.hours, amount: all.amount,
                                method: student(initials)?.paysBy ?? "", parts: months.count > 1 ? months.map(part) : []))
    }

    /// The monthly message or the reminder, filled in. `nil` without a template.
    func tutoringMessage(for payment: Payment, reminder: Bool, merged: Bool = false) -> String? {
        let (template, values) = message(invoices(for: payment, merged: merged), reminder: reminder)
        return template.text.isEmpty ? nil : MessageTemplate.fill(template.text, values)
    }

    /// What Jose's edits to a message teach about that student's messages: the file to write, its new text (`nil` when it stays as it is), and what stayed out of it.
    func learned(from edited: String, payment: Payment, reminder: Bool, merged: Bool = false) -> (path: String, text: String?, learned: MessageTemplate.Learned) {
        let (template, values) = message(invoices(for: payment, merged: merged), reminder: reminder)
        let (before, after) = (MessageTemplate.language(template.text), MessageTemplate.language(edited))
        // Another language: nothing of the old wording is kept.
        let fresh = template.text.isEmpty || (before != nil && after != nil && before != after)
        let learned = MessageTemplate.learn(edited, from: template.text, values, fresh: fresh)
        return (template.path, learned.template == template.text ? nil : learned.template, learned)
    }

    /// An invoice by its id ("2026-11-AB"), recorded or still to come.
    func payment(_ id: String) -> Payment? { (allPayments + monthEnd + thisMonthSoFar).first { $0.id == id } }

    /// A lesson in the week rail: logged in the Classes note, or on the tutoring calendar.
    struct WeekLesson: Identifiable {
        let id: String
        let start: Date
        let initials: String
        /// "17:00–18:00" for a calendar lesson, "1.5 h" for one from the note.
        let detail: String
        let past: Bool
    }

    /// This week's lessons, Monday to Sunday. With dated lessons from the Classes note, those are the record and
    /// the calendar adds only lessons still to come; otherwise the calendar alone.
    var weekLessons: [WeekLesson] {
        let start = cal.weekStart(now)
        let end = cal.add(days: 7, to: start)
        let dated = data.tutoring.lessonDates.filter { $0.date >= start && $0.date < end }
        let logged = dated.enumerated().map { index, lesson in
            WeekLesson(id: "note-\(index)", start: lesson.date, initials: lesson.initials,
                       detail: Self.hoursText(lesson.hours), past: true)
        }
        let events = tutoringEvents.filter { $0.start >= start && $0.start < end && (data.tutoring.lessonDates.isEmpty || $0.end > now) }
        let planned = events.map { event in
            WeekLesson(id: event.id, start: event.start, initials: event.title.trimmingCharacters(in: .whitespaces),
                       detail: timeRange(event.start, event.end), past: event.end <= now)
        }
        return (logged + planned).sorted { $0.start < $1.start }
    }

    /// The next lesson, and the messages that wait. The hours and the money are on the gauge and beside it.
    var tutoringSummary: [Phrase] {
        var phrases: [Phrase] = []
        if let next = weekLessons.first(where: { !$0.past }) {
            let days = cal.days(from: today, to: next.start)
            let day = days == 0 ? "today" : days == 1 ? "tomorrow" : cal.format(next.start, "EEEE")
            phrases += [Phrase(text: "Next lesson: \(studentName(next.initials))", strong: true), Phrase(text: ", \(day), \(next.detail).")]
        } else {
            phrases.append(Phrase(text: "No more lessons this week."))
        }
        if !monthEnd.isEmpty { phrases.append(Phrase(text: " \(Self.plural(monthEnd.count, "month-end message")) to send.", strong: true)) }
        return phrases
    }
}
