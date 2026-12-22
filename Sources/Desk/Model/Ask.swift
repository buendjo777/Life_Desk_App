import Foundation

/// A question about his own data: "spent on food last month", "¿cuántas horas di clase en octubre?".
/// Rules read it and Desk's own code counts the answer. A question with a word the rules do not know gets no answer rather than a wrong one;
/// the Mac's own language model may then put it in these words (`AskModel`), and it is read by the same rules.
struct Ask: Equatable {
    enum Measure: CaseIterable { case due, owed, balance, spent, received, earned, slept, taught, distance, trained }
    enum Unit: String { case day, week, month }
    enum Shape: Equatable { case total, count, most, last, per(Unit) }
    struct Period: Equatable {
        var from: Date
        /// The last day of it.
        var to: Date
        var name: String
    }

    var measure: Measure
    var shape = Shape.total
    var period: Period
    /// None: all of them.
    var categories: [SpendCategory] = []
    /// A place, a student, a sport or a date's name, as it is spelled in the question.
    var word: String?

    // MARK: Words

    private static func list(_ words: String) -> [String] { words.split(separator: " ").map { $0.replacingOccurrences(of: "_", with: " ") } }
    private static let measures: [(Measure, [String])] = [
        (.due, list("deadlines deadline due plazos plazo entregas entrega entregar vence vencen exam exams examen examenes")),
        (.owed, list("owes owe owed debe deben")),
        (.balance, list("balance saldo")),
        (.spent, list("spend spent spending cost costs pay paid payment payments expense expenses bill bills bought gaste gastado gasto gastos gastar cuesta costado pague pagado pagos pago")),
        (.received, list("receive received income ingresos ingreso recibi recibido cobre cobrado")),
        (.earned, list("earn earned earning earnings make made gane ganado gano ganar")),
        (.slept, list("sleep slept sleeping dormi dormido duermo sueno")),
        (.taught, list("teach taught teaching lesson lessons class classes tutoring clases clase ensene ensenado")),
        (.distance, list("how_far distance km kilometres kilometers kilometros distancia")),
        (.trained, list("train trained training trainings workout workouts exercise entrene entrenado entreno entrenos entrenamientos entrenamiento ejercicio")),
    ]
    private static let sports: [(String, [String])] = [
        ("Run", list("run ran runs running corri corrido correr carrera carreras")), ("Ride", list("ride rode rides bike cycling cycled bici")),
        ("Swim", list("swim swam swimming nade nadado nadar")), ("Strength", list("gym strength weights gimnasio pesas fuerza")), ("Walk", list("walk walked walking hike andado andar caminar")),
    ]
    private static let categories: [(SpendCategory, [String])] = [
        (.food, list("eating_out takeaways takeaway dinners dinner lunches lunch restaurants restaurant restaurantes restaurante comer_fuera")), (.groceries, list("groceries grocery supermarket supermercado supermercados super")),
        (.transport, list("transport transporte metro bus taxis taxi trains")), (.shopping, list("shopping clothes ropa compras")), (.subscriptions, list("subscriptions subscription suscripciones suscripcion")),
        (.travel, list("travel travelling trips flights flight viajes viaje vuelos vuelo")), (.home, list("home rent casa alquiler piso")), (.health, list("health pharmacy salud farmacia")),
        (.fun, list("going_out parties party bars fiesta fiestas ocio salir")), (.people, list("people friends gente amigos")), (.cash, list("cash efectivo")),
    ]
    private static let months: [[String]] = [
        list("january enero jan ene"), list("february febrero feb"), list("march marzo mar"), list("april abril apr abr"), list("may mayo"), list("june junio jun"), list("july julio jul"),
        list("august agosto aug ago"), list("september septiembre sept sep"), list("october octubre oct"), list("november noviembre nov"), list("december diciembre dec dic"),
    ]
    /// Words that change nothing.
    private static let filler = Set(list("""
        how much many did do does i have has had my me mine the a an on in at for of to from with and is was were been total sum all money euros euro eur what whats which who when where \
        hours hour time times long tell show number amount altogether so far up until now during each every average mean usually average_of by there this that it get got give spend_on \
        cuanto cuanta cuantos cuantas he ha hemos en de del la el los las un una por para con mi me yo y que cual cuales quien cuando dinero total veces horas hora tiempo di dado dimos \
        media promedio hasta ahora fue es son lo al cada le se tengo tiene hay dame dime days day nights night weeks week months month dias dia noches noche semanas semana meses mes \
        yet still next now right already just upcoming recently lately s ve go went well her his their \
        proximo proxima siguiente ya todavia aun mismo mis esta estas este estos llevo voy ido bien
        """))

    // MARK: Reading

    /// `said`: the question as he typed it, when `text` is the language model's version of it. A time the model dropped is taken from there, and so is "food".
    init?(_ text: String, in d: Derived, said: String? = nil) {
        var rest = Self.plain(text), original = said.map(Self.plain) ?? " "
        func take(_ words: [String]) -> Bool {
            guard let found = words.lazy.compactMap({ rest.range(of: " \($0) ") }).first else { return false }
            rest.replaceSubrange(found, with: " ")
            return true
        }
        // Desk knows who owes him, not what he owes.
        guard rest.count > 4, !rest.contains(" i owe ") else { return nil }
        // "How many hours did I spend training" is not about money, and "who has not paid" is about invoices.
        let hours = [" hours ", " hour ", " long ", " horas ", " tiempo "].contains(where: rest.contains)
        let unpaid = [" not paid ", " t paid ", " not pay ", " no ha pagado ", " no han pagado ", " no me ha pagado ", " no me han pagado "].contains(where: rest.contains)
        if unpaid { _ = take(["not paid", "t paid", "not pay", "no me ha pagado", "no me han pagado", "no ha pagado", "no han pagado"]) }
        let exam = [" exam ", " exams ", " examen ", " examenes "].contains(where: rest.contains)
        let period = Self.period(&rest, d) ?? Self.period(&original, d)

        var shape = Shape.total
        for (unit, words) in [(Unit.month, Self.list("per_month a_month each_month al_mes por_mes cada_mes")), (.week, Self.list("per_week a_week each_week a_la_semana por_semana cada_semana")),
                              (.day, Self.list("per_day a_day each_day per_night a_night al_dia por_dia cada_dia"))] where take(words) { shape = .per(unit) }
        let average = take(["average", "mean", "media", "medio", "promedio"])
        let count = !hours && [" how many ", " times ", " often ", " cuantas ", " cuantos ", " veces "].contains(where: rest.contains)
        _ = take(["often"])
        let most = take(Self.list("most_expensive most biggest largest highest longest mayor maximo mas_caro mas_cara mas_largo mas"))
        let last = !most && take(Self.list("last_time la_ultima_vez ultima_vez last ultimo ultima"))

        var measure: Measure? = unpaid ? .owed : nil
        for (candidate, words) in Self.measures where measure == nil && take(words) {
            if hours, [.spent, .received, .earned].contains(candidate) { continue }
            measure = candidate
        }
        var sport: String?
        if measure != .spent {
            for (name, words) in Self.sports where sport == nil && take(words) { sport = name }
            if sport != nil, measure == nil || measure == .taught { measure = .trained }
        }
        // A second word for the same thing: "money earned from tutoring lessons", "hours of training this week", "who owes for lessons".
        let same: [Measure: [Measure]] = [.earned: [.taught], .trained: [.spent], .distance: [.trained], .owed: [.spent, .taught]]
        if let measure { for (other, words) in Self.measures where other == measure || same[measure]?.contains(other) == true { while take(words) {} } }
        if measure == .owed { _ = take(Self.list("parents parent padres families family familias students student alumnos")) }
        if measure == nil || measure == .spent {
            for (candidate, words) in Self.categories where categories.isEmpty && take(words) { categories = [candidate] }
            // Food is what he eats out and what he cooks.
            let food = ["food", "comida"], typed = food.contains { original.contains(" \($0) ") }
            if take(food) && categories.isEmpty || typed && categories == [.food] { categories = [.food, .groceries] }
            if !categories.isEmpty { measure = .spent }
        }

        // What is left must be a name he has, or the question is not understood.
        let left = rest.split(separator: " ").map(String.init).filter { !Self.filler.contains($0) && Int($0) == nil }
        if !left.isEmpty {
            let name = left.joined(separator: " ")
            if measure == nil || measure == .taught || measure == .earned || measure == .owed, Self.isStudent(name, d) {
                measure = measure ?? .taught
            } else if measure == nil || measure == .spent || measure == .received, name.count > 2, d.data.finance.transactions.filter({ Self.names($0.name, name) }).count > 1 {
                measure = measure ?? .spent
            } else if measure != .due || !d.distinctDeadlines.contains(where: { Self.names($0.title, name) }) {
                return nil
            }
            word = name
        } else if measure == .due, exam {
            word = "exam"
        }
        guard let measure else { return nil }
        if let sport { word = sport }
        self.measure = measure
        self.period = period ?? (last ? Self.ever(d) : Self.usual(measure, d))
        self.shape = most ? .most : last ? .last : count ? .count : shape != .total ? shape : average ? .per(measure == .spent || measure == .received || measure == .earned ? .month : .week) : .total
    }

    /// Lower case, no accents, one space around every word.
    private static func plain(_ text: String) -> String { " " + Derived.folded(text).split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " " }
    /// Whole words only: "can" is not Canteen.
    private static func names(_ text: String, _ word: String) -> Bool { plain(text).contains(" \(word) ") }
    private static func isStudent(_ name: String, _ d: Derived) -> Bool { d.data.tutoring.lessons.contains { Derived.folded($0.initials) == name || names($0.student, name) } }

    private static func usual(_ measure: Measure, _ d: Derived) -> Period {
        switch measure {
        case .spent, .received: month(d.today, d)
        case .slept: Period(from: d.cal.add(days: -6, to: d.today), to: d.today, name: "Last 7 nights")
        default: year(d.thisYear, d)
        }
    }

    // MARK: Periods

    private static func ever(_ d: Derived) -> Period { Period(from: d.cal.date(year: d.firstYear, month: 1, day: 1) ?? d.today, to: d.today, name: "Since \(d.firstYear)") }

    private static func month(_ day: Date, _ d: Derived) -> Period {
        let from = d.cal.monthStart(day), end = d.cal.add(days: -1, to: d.cal.add(months: 1, to: from)), now = d.cal.monthStart(d.today) == from
        let name = d.cal.format(from, d.cal.calendar.component(.year, from: from) == d.thisYear ? "MMMM" : "MMMM yyyy")
        return Period(from: from, to: now ? d.today : end, name: now ? name + " so far" : name)
    }

    private static func year(_ year: Int, _ d: Derived) -> Period {
        let from = d.cal.date(year: year, month: 1, day: 1) ?? d.today, end = d.cal.date(year: year, month: 12, day: 31) ?? d.today
        return Period(from: from, to: min(end, d.today), name: year == d.thisYear ? "\(year) so far" : String(year))
    }

    /// Takes the words of a period out of the question.
    private static func period(_ question: inout String, _ d: Derived) -> Period? {
        let cal = d.cal, today = d.today
        var rest = question
        defer { question = rest }
        func take(_ words: String) -> Bool {
            guard let found = list(words).lazy.compactMap({ rest.range(of: " \($0) ") }).first else { return false }
            rest.replaceSubrange(found, with: " ")
            return true
        }
        func days(_ count: Int, _ name: String) -> Period { Period(from: cal.add(days: 1 - count, to: today), to: today, name: name) }
        func week(_ start: Date, _ name: String) -> Period { Period(from: start, to: min(today, cal.add(days: 6, to: start)), name: name) }
        if let found = rest.firstMatch(of: #/ (?:last|past|ultimos|ultimas) (\d{1,3}) (day|dia|night|noche|week|semana|month|mes)[a-z]* /#), let count = Int(found.1), count > 0 {
            let unit = String(found.2)
            rest.replaceSubrange(found.range, with: " ")
            if ["month", "mes"].contains(unit) {
                return Period(from: cal.add(days: 1, to: cal.add(months: -count, to: today)), to: today, name: "Last \(Derived.plural(count, "month"))")
            }
            let weeks = ["week", "semana"].contains(unit)
            return days(weeks ? count * 7 : count, "Last \(Derived.plural(count, weeks ? "week" : "day"))")
        }
        if take("yesterday ayer") { return Period(from: cal.add(days: -1, to: today), to: cal.add(days: -1, to: today), name: "Yesterday") }
        if take("today hoy") { return Period(from: today, to: today, name: "Today") }
        if take("last_night anoche") { return Period(from: today, to: today, name: "Last night") }
        if take("this_week esta_semana") { return week(cal.weekStart(today), "This week so far") }
        if take("last_week la_semana_pasada semana_pasada") { return week(cal.add(days: -7, to: cal.weekStart(today)), "Last week") }
        if take("this_month este_mes") { return month(today, d) }
        if take("last_month el_mes_pasado mes_pasado") { return month(cal.add(days: -1, to: cal.monthStart(today)), d) }
        if take("this_year este_ano") { return year(d.thisYear, d) }
        if take("last_year el_ano_pasado ano_pasado") { return year(d.thisYear - 1, d) }
        if take("ever all_time in_total siempre en_total") { return ever(d) }
        let since = take("since desde")
        var found: Period?
        for (index, names) in months.enumerated() where found == nil {
            for name in names {
                guard let range = rest.range(of: " \(name) ") else { continue }
                rest.replaceSubrange(range, with: " ")
                var wanted: Int?
                if let match = rest.firstMatch(of: #/ (20\d\d) /#) {
                    wanted = Int(match.1)
                    rest.replaceSubrange(match.range, with: " ")
                }
                // Without a year: the last one that has begun.
                let years = wanted.map { [$0] } ?? [d.thisYear, d.thisYear - 1]
                found = years.lazy.compactMap { cal.date(year: $0, month: index + 1, day: 1) }.first { $0 <= today }.map { month($0, d) }
                break
            }
        }
        if found == nil, let match = rest.firstMatch(of: #/ (20\d\d) /#), let wanted = Int(match.1), wanted <= d.thisYear {
            rest.replaceSubrange(match.range, with: " ")
            found = year(wanted, d)
        }
        if since, let from = found?.from { return Period(from: from, to: today, name: "Since \(cal.format(from, "d MMMM yyyy"))") }
        return found
    }

    // MARK: Counting

    struct Answer {
        let value: [Figure.Part]
        let title: String
        let period: String
        var note: String?
        var rows: [(title: String, value: String)] = []
    }

    private struct Item {
        let date: Date, title: String, value: Double
        /// Lessons in a month's total; everything else comes one by one.
        var count = 1
    }

    private func items(_ d: Derived, in period: Period) -> [Item] {
        let end = d.cal.add(days: 1, to: period.to)
        func within(_ date: Date) -> Bool { date >= period.from && date < end }
        func payments(_ list: [Transaction]) -> [Item] {
            list.compactMap { item in
                guard categories.isEmpty || categories.contains(item.category), word.map({ Self.names(item.name, $0) }) ?? true, let date = Parse.day(item.date, d.cal), within(date) else { return nil }
                return Item(date: date, title: item.name, value: abs(item.amount))
            }
        }
        switch measure {
        case .spent: return payments(d.spending)
        case .received: return payments(d.data.finance.transactions.filter { $0.amount > 0 && $0.own != true && $0.currency == d.data.settings.currency })
        case .taught, .earned:
            var rates: [String: Double] = [:]
            for row in d.data.tutoring.lessons where row.hours > 0 { rates[row.initials + row.month] = row.amount.map { $0 / row.hours } ?? row.rate }
            func his(_ initials: String) -> String? {
                let name = d.studentName(initials)
                return word.map { Self.names(name, $0) || Derived.folded(initials) == $0 } ?? true ? name : nil
            }
            // Some lessons in the note have no date. A whole month is its total, as in History; dates are for parts of one, and for single lessons.
            let whole = shape == .most || shape == .last ? [] : Set(d.data.tutoring.lessons.map(\.month)).filter { month in
                guard let first = Parse.day(month + "-01", d.cal), first <= d.today else { return false }
                return period.from <= first && period.to >= min(d.today, d.cal.add(days: -1, to: d.cal.add(months: 1, to: first)))
            }
            let months = d.data.tutoring.lessons.filter { whole.contains($0.month) }.compactMap { row -> Item? in
                guard let name = his(row.initials), let first = Parse.day(row.month + "-01", d.cal) else { return nil }
                return Item(date: first, title: name, value: measure == .taught ? row.hours : row.amount ?? row.hours * (row.rate ?? 0), count: row.lessons)
            }
            return months + d.taughtDays.filter { within($0.date) && !whole.contains(d.cal.monthKey($0.date)) }.compactMap { lesson in
                guard let name = his(lesson.initials) else { return nil }
                let rate = rates[lesson.initials + d.cal.monthKey(lesson.date)] ?? d.data.tutoring.students.first { $0.initials == lesson.initials }?.rate ?? 0
                return Item(date: lesson.date, title: name, value: measure == .taught ? lesson.hours : lesson.hours * rate)
            }
        case .distance: return d.data.activities.filter { within($0.date.date) && (word == nil || $0.type == word) }.compactMap { sport in sport.distanceM.map { Item(date: sport.date.date, title: sport.type, value: $0 / 1000) } }
        case .trained: return d.data.activities.filter { within($0.date.date) && (word == nil || $0.type == word) }.map { Item(date: $0.date.date, title: $0.type, value: Double($0.durationS) / 3600) }
        case .slept: return d.data.body.filter { within($0.date.date) }.compactMap { night in night.sleepS.map { Item(date: night.date.date, title: d.cal.format(night.date.date, "EEEE d MMMM"), value: Double($0) / 3600) } }
        case .due, .owed, .balance: return []
        }
    }

    private func parts(_ value: Double, _ d: Derived) -> [Figure.Part] {
        switch measure {
        case .taught: [.init(text: Parse.number((value * 10).rounded() / 10)), .init(text: "h", unit: true)]
        case .distance: [.init(text: Parse.number((value * 10).rounded() / 10)), .init(text: "km", unit: true)]
        case .trained, .slept: Derived.parts(minutes: Int((value * 60).rounded()))
        default: [.init(text: d.money(value >= 100 ? value.rounded() : value))]
        }
    }

    private func text(_ value: Double, _ d: Derived) -> String { parts(value, d).map(\.text).joined(separator: " ") }

    func answer(_ d: Derived) -> Answer? {
        switch measure {
        case .balance:
            guard let first = d.balances.first, !d.data.finance.accounts.isEmpty else { return nil }
            return Answer(value: [.init(text: first)], title: "in the bank", period: d.bankStatus, rows: d.balances.dropFirst().map { ("Another currency", $0) })
        case .owed:
            let waiting = d.waitingForPayment.filter { row in word.map { Self.names(d.studentName(row.initials), $0) || Derived.folded(row.initials) == $0 } ?? true }
            return Answer(value: [.init(text: d.money(word == nil ? d.owedAmount : waiting.map(\.amount).reduce(0, +)))], title: "still to be paid to you", period: "Today",
                          rows: waiting.prefix(5).map { ("\(d.studentName($0.initials)), \(d.monthName($0.month, pattern: "LLLL"))", d.money($0.amount)) })
        case .due:
            let dates = d.distinctDeadlines.filter { date in word.map { Self.names(date.title, $0) } ?? true }.prefix(5)
            guard let next = dates.first else { return nil }
            return Answer(value: [.init(text: String(next.daysLeft)), .init(text: next.daysLeft == 1 ? "day" : "days", unit: true)], title: "until \(next.title)", period: d.cal.format(next.date, "EEEE d MMMM"),
                          rows: dates.dropFirst().map { ($0.title, d.cal.weekdayDay($0.date)) })
        default: break
        }
        let found = items(d, in: period), total = found.map(\.value).reduce(0, +), count = found.map(\.count).reduce(0, +)
        let one = [Measure.taught: "lesson", .earned: "lesson", .trained: "session", .distance: "session", .slept: "night"][measure] ?? "payment"
        let about = subject(d)
        guard !found.isEmpty else { return Answer(value: [.init(text: "0")], title: about, period: period.name, note: "Nothing recorded in that time.") }
        var answer: Answer
        let length = Double(d.cal.days(from: period.from, to: period.to) + 1)
        switch shape {
        case .most:
            let top = found.max { $0.value < $1.value }!
            answer = Answer(value: parts(top.value, d), title: "the most: \(top.title)", period: d.cal.format(top.date, "EEEE d MMMM yyyy"))
            answer.rows = found.sorted { $0.value > $1.value }.dropFirst().prefix(4).map { ("\($0.title), \(d.cal.shortDay($0.date))", text($0.value, d)) }
            return answer
        case .last:
            let recent = found.sorted { $0.date > $1.date }, ago = d.cal.days(from: recent[0].date, to: d.today)
            answer = Answer(value: ago > 1 ? [.init(text: String(ago)), .init(text: "days ago", unit: true)] : [.init(text: ago == 1 ? "Yesterday" : "Today")],
                            title: "\(recent[0].title), \(text(recent[0].value, d))", period: d.cal.format(recent[0].date, "EEEE d MMMM yyyy"))
            answer.rows = recent.dropFirst().prefix(4).map { ("\($0.title), \(d.cal.shortDay($0.date))", text($0.value, d)) }
            return answer
        case .count: answer = Answer(value: [.init(text: String(count)), .init(text: count == 1 ? one : one + "s", unit: true)], title: about, period: period.name, note: text(total, d) + " in all.")
        case .per(let unit):
            let spans = max(1, length / [Unit.day: 1, .week: 7, .month: 365.25 / 12][unit]!)
            answer = Answer(value: parts(measure == .slept ? total / Double(found.count) : total / spans, d), title: "\(about), a \(measure == .slept ? "night" : unit.rawValue)", period: period.name,
                            note: "From \(Derived.plural(count, one)).")
        case .total where measure == .slept:
            answer = Answer(value: parts(total / Double(found.count), d), title: found.count == 1 ? about : "\(about), a night", period: period.name, note: found.count == 1 ? nil : "From \(Derived.plural(found.count, one)).")
        case .total: answer = Answer(value: parts(total, d), title: about, period: period.name, note: Derived.plural(count, one) + (change(total, d) ?? "") + ".")
        }
        if measure != .slept {
            let groups = Dictionary(grouping: found, by: \.title).map { ($0.key, $0.value.map(\.value).reduce(0, +), $0.value.map(\.count).reduce(0, +)) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
            if groups.count > 1 { answer.rows = groups.prefix(4).map { ("\($0.0), \(Derived.plural($0.2, one))", text($0.1, d)) } }
        }
        return answer
    }

    private func subject(_ d: Derived) -> String {
        let name = word.map { word in
            d.data.tutoring.lessons.first { Self.names($0.student, word) || Derived.folded($0.initials) == word }?.student ?? word.capitalized
        }
        return switch measure {
        case .spent: "spent" + (categories.isEmpty ? "" : " on " + categories.map { $0.title.lowercased() }.joined(separator: " and ")) + (word.map { " at \($0.capitalized)" } ?? "")
        case .received: "received" + (word.map { " from \($0.capitalized)" } ?? "")
        case .earned: "earned teaching" + (name.map { " \($0)" } ?? "")
        case .taught: "taught" + (name.map { " to \($0)" } ?? "")
        case .distance: word.map { ["Run": "run", "Ride": "ridden", "Swim": "swum", "Walk": "walked"][$0] ?? "covered" } ?? "covered"
        case .trained: word.map { ["Run": "running", "Ride": "riding", "Swim": "swimming", "Strength": "of strength", "Walk": "walking"][$0] ?? "trained" } ?? "trained"
        default: "slept"
        }
    }

    /// ", 12% less than October": against the time before, as long as this one.
    private func change(_ total: Double, _ d: Derived) -> String? {
        let cal = d.cal, before: Period
        if cal.day(period.from) == 1, cal.monthStart(period.to) == period.from {
            let from = cal.add(months: -1, to: period.from), end = cal.add(days: -1, to: period.from), whole = cal.add(days: 1, to: period.to) == cal.add(months: 1, to: period.from)
            before = Period(from: from, to: whole ? end : min(end, cal.add(days: cal.day(period.to) - 1, to: from)), name: (whole ? "" : "the same days of ") + cal.format(from, "MMMM"))
        } else if period.name.hasPrefix("Since") {
            return nil
        } else if cal.format(period.from, "d M") == "1 1" {
            let year = cal.calendar.component(.year, from: period.from) - 1
            before = Period(from: cal.add(months: -12, to: period.from), to: cal.add(months: -12, to: period.to), name: cal.format(period.to, "d M") == "31 12" ? String(year) : "the same days of \(year)")
        } else {
            let length = cal.days(from: period.from, to: period.to) + 1
            before = Period(from: cal.add(days: -length, to: period.from), to: cal.add(days: -1, to: period.from), name: length == 1 ? "the day before" : "the \(length) days before")
        }
        let old = items(d, in: before).map(\.value).reduce(0, +)
        guard old > 0 else { return nil }
        let share = total / old - 1
        return abs(share) < 0.005 ? ", the same as \(before.name)" : ", \(abs(share) >= 2 ? String(format: "%.0f times", total / old) : "\(Int((abs(share) * 100).rounded()))% \(share > 0 ? "more" : "less") than") \(before.name)"
    }

    /// The question as Desk read it, for the line under an answer the language model helped with.
    func readAs(_ d: Derived) -> String { "\(subject(d)), \(period.name.lowercased())" }
}

/// "add call the lab tomorrow": a task and its day.
struct QuickTask: Equatable {
    let title: String
    let due: Date?

    private static let days = [["sunday", "domingo"], ["monday", "lunes"], ["tuesday", "martes"], ["wednesday", "miercoles"], ["thursday", "jueves"], ["friday", "viernes"], ["saturday", "sabado"]]
    private static let months = ["jan|ene", "feb", "mar", "apr|abr", "may", "jun", "jul", "aug|ago", "sep", "oct", "nov", "dec|dic"]

    init?(_ text: String, _ d: Derived) {
        let whole = text.trimmingCharacters(in: .whitespaces)
        guard let start = ["add ", "todo ", "task ", "anade ", "apunta ", "tarea ", "+ "].first(where: { Derived.folded(whole).hasPrefix($0) }) else { return nil }
        var letters = Array(String(whole.dropFirst(start.count)))
        let folded = Derived.folded(String(letters))
        var due: Date?
        // The day is taken out of the title, unless the letters no longer line up.
        if folded.count == letters.count, let (range, date) = Self.day(folded, d) {
            due = date
            letters.removeSubrange(range)
        }
        title = String(letters).split(separator: " ").joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.-"))
        self.due = due
        if title.isEmpty { return nil }
    }

    private static func day(_ text: String, _ d: Derived) -> (Range<Int>, Date)? {
        func find(_ pattern: String) -> (range: Range<Int>, groups: [String])? {
            guard let regex = try? NSRegularExpression(pattern: "(?:^|\\s)(?:(?:on|by|for|due|until|para el|para|el|antes del)\\s+)?(?:\(pattern))(?=[\\s,.]|$)"),
                  let match = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).last, let range = Range(match.range, in: text) else { return nil }
            let from = text.distance(from: text.startIndex, to: range.lowerBound)
            return (from..<(from + text.distance(from: range.lowerBound, to: range.upperBound)), (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
        }
        let cal = d.cal, today = d.today
        /// The next time that day of that month comes.
        func date(_ day: Int?, _ month: Int?) -> Date? {
            guard let day, let month, (1...12).contains(month), (1...31).contains(day) else { return nil }
            return [d.thisYear, d.thisYear + 1].lazy.compactMap { cal.date(year: $0, month: month, day: day) }.first { $0 >= today && cal.day($0) == day }
        }
        if let found = find("tomorrow|manana") { return (found.range, cal.add(days: 1, to: today)) }
        if let found = find("today|tonight|hoy") { return (found.range, today) }
        if let found = find("in (\\d{1,3}) days?|en (\\d{1,3}) dias?"), let count = Int(found.groups[0] + found.groups[1]) { return (found.range, cal.add(days: count, to: today)) }
        for (index, names) in days.enumerated() {
            if let found = find("(?:next |this |proximo |este )?(?:\(names.joined(separator: "|")))") {
                let ahead = (index + 1 - cal.calendar.component(.weekday, from: today) + 7) % 7
                return (found.range, cal.add(days: ahead == 0 ? 7 : ahead, to: today))
            }
        }
        for (index, name) in months.enumerated() {
            if let found = find("(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of |de )?(?:\(name))[a-z]*"), let day = date(Int(found.groups[0]), index + 1) { return (found.range, day) }
        }
        if let found = find("(\\d{1,2})/(\\d{1,2})"), let day = date(Int(found.groups[0]), Int(found.groups[1])) { return (found.range, day) }
        return nil
    }
}
