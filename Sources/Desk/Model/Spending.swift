import Foundation

/// What a payment was for. Revolut sends no merchant category, so Desk guesses from the name and Jose
/// corrects a guess with one click, which is kept for that name in `finance/categories.json`.
enum SpendCategory: String, CaseIterable, Identifiable, Codable {
    case food, groceries, transport, shopping, subscriptions, travel, home, health, fun, people, cash, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .food: "Eating out"
        case .groceries: "Groceries"
        case .transport: "Transport"
        case .shopping: "Shopping"
        case .subscriptions: "Subscriptions"
        case .travel: "Travel"
        case .home: "Home"
        case .health: "Health"
        case .fun: "Going out"
        case .people: "People"
        case .cash: "Cash"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .food: "fork.knife"
        case .groceries: "cart"
        case .transport: "tram"
        case .shopping: "bag"
        case .subscriptions: "repeat"
        case .travel: "airplane"
        case .home: "house"
        case .health: "cross.case"
        case .fun: "ticket"
        case .people: "person.2"
        case .cash: "banknote"
        case .other: "ellipsis.circle"
        }
    }

    /// Its colour in `Theme.hues`.
    var hue: Int {
        switch self {
        case .food: 0
        case .groceries: 1
        case .transport: 2
        case .shopping: 3
        case .subscriptions: 4
        case .travel: 5
        case .home: 6
        case .health: 7
        case .fun: 8
        case .people: 10
        case .cash, .other: 9
        }
    }

    /// Checked in this order, so "Uber Eats" is food before "Uber" is transport.
    private static let order: [SpendCategory] = [.subscriptions, .food, .travel, .transport, .groceries, .home, .health, .fun, .shopping]

    /// Lower-case pieces of a merchant's name. A space at either end makes it a whole word.
    private var words: [String] {
        switch self {
        case .subscriptions: ["spotify", "netflix", "apple.com", "itunes", "icloud", "google", "youtube", "prime video", "amazon prime",
                              "disney", "hbo", " max ", "chatgpt", "openai", "anthropic", "claude", "adobe", "microsoft", "notion",
                              "dropbox", "patreon", "duolingo", "strava", "audible", "dazn", "crunchyroll", "uber one"]
        case .food: ["restaura", "cafe", "coffee", "starbucks", "mcdonald", "burger", "kfc", "taco", "pizza", "domino", "glovo", "just eat",
                     "uber eats", "deliveroo", "doordash", " bar ", "cerveceria", "sushi", "kebab", "bakery", "panaderia", "chipotle",
                     "five guys", "goiko", "vips", "rodilla", "montaditos", "dunkin", "canteen", "cantina", "bistro", "grill", "tapas",
                     "taberna", "meson", "brunch", "wendy", "chick-fil", "pollo", "food", "diner", "pub "]
        case .travel: ["ryanair", "iberia", "vueling", "easyjet", "air europa", "airbnb", "booking", "hotel", "hostel", "expedia", "airline",
                       "american air", "delta air", "united air", "lufthansa", "swiss int", "tap air", "aena", "airport", "jetblue",
                       "spirit air", "volotea", "flight"]
        case .transport: ["uber", "cabify", "bolt", "lyft", "renfe", "metro", " emt ", "crtm", "taxi", " bus ", "alsa", "blablacar", "parking",
                          "gasolin", "repsol", "cepsa", " bp ", "shell", "galp", "peaje", " mta ", "citi bike", " lime ", "iryo", "ouigo",
                          " sbb ", "transport", "tfl ", "train", "toll", "tube ", "underground"]
        case .groceries: ["mercadona", "carrefour", "lidl", "aldi", " dia ", "alcampo", "eroski", "hipercor", "supermerc", "supermarket",
                          "coviran", "ahorramas", "consum", "spar ", "publix", "whole foods", "trader joe", "walmart", "costco", "kroger",
                          "migros", " coop", "tesco", "sainsbury", "market", "fruteria", "carniceria", "grocery", "7-eleven", "7 eleven"]
        case .home: ["rent", "alquiler", "iberdrola", "endesa", "naturgy", "vodafone", "movistar", "orange", " digi ", "ikea", "leroy",
                     "lowi", " o2 ", "electric", "water", "internet", "t-mobile", "verizon", "at&t"]
        case .health: ["farmacia", "pharmacy", " cvs ", "walgreens", " gym", "fitness", "basic-fit", "dentist", "dental", "clinic", "hospital",
                       "doctor", "physio", "fisio", "sanitas", "adeslas", "optic"]
        case .fun: ["cinema", " cine", "yelmo", "kinepolis", "theatre", "theater", "teatro", "ticketmaster", "concert", "museum", "museo",
                    "bowling", "steam", "playstation", "nintendo", "xbox", "entradas", "fever", "padel", "golf", "club", "stadium", "amc "]
        case .shopping: ["amazon", "zara", "h&m", "primark", "mango", "pull&bear", "bershka", "uniqlo", "corte ingles", "decathlon", "fnac",
                         "mediamarkt", "apple store", "aliexpress", "shein", "nike", "adidas", "target", "best buy", "sephora", "druni",
                         "store", "shop", "tienda", "mall", "outlet"]
        case .people, .cash, .other: []
        }
    }

    /// The guess for a merchant. Money to a person (a transfer with no shop's name) is People; a cash machine is Cash.
    static func guess(name: String, kind: String?) -> SpendCategory {
        if kind == "ATM" { return .cash }
        let text = " " + name.lowercased().folding(options: .diacriticInsensitive, locale: nil) + " "
        if let found = order.first(where: { category in category.words.contains { text.contains($0) } }) { return found }
        return kind == "TRANSFER" ? .people : .other
    }
}

/// The country of a trip, from the currency paid in.
enum TripCountry {
    private static let names = [
        "USD": "United States", "GBP": "United Kingdom", "CHF": "Switzerland", "SEK": "Sweden", "NOK": "Norway", "DKK": "Denmark",
        "PLN": "Poland", "CZK": "Czechia", "HUF": "Hungary", "RON": "Romania", "MAD": "Morocco", "JPY": "Japan", "MXN": "Mexico",
        "CAD": "Canada", "AUD": "Australia", "TRY": "Türkiye", "ISK": "Iceland", "THB": "Thailand", "AED": "United Arab Emirates",
        "BRL": "Brazil", "ARS": "Argentina", "COP": "Colombia", "CNY": "China", "HKD": "Hong Kong", "SGD": "Singapore", "INR": "India",
    ]

    static func name(_ currency: String) -> String { names[currency] ?? currency }
}
