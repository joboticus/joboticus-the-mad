import Foundation

// All amounts are whole numbers of the currency's smallest unit (cents for USD),
// so nothing is ever lost to decimal rounding.

enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case food, transport, others

    var id: String { rawValue }

    var label: String {
        switch self {
        case .food: return "Food"
        case .transport: return "Transport"
        case .others: return "Others"
        }
    }

    var symbol: String {
        switch self {
        case .food: return "fork.knife"
        case .transport: return "car.fill"
        case .others: return "tag.fill"
        }
    }
}

struct Person: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
}

/// What one person put in toward an expense.
struct Payment: Codable, Hashable {
    var personID: UUID
    var cents: Int
}

struct Expense: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var category: ExpenseCategory
    var date: Date
    /// Usually one entry; several when the bill was paid by more than one person.
    var payments: [Payment]
    /// The people who share this expense evenly.
    var splitAmong: [UUID]

    var totalCents: Int { payments.reduce(0) { $0 + $1.cents } }

    func involves(_ personID: UUID) -> Bool {
        splitAmong.contains(personID) || payments.contains { $0.personID == personID }
    }
}

/// Money handed from one person to another to settle up.
struct Settlement: Identifiable, Codable, Hashable {
    var id = UUID()
    var fromID: UUID
    var toID: UUID
    var cents: Int
    var date: Date
}

struct ExpenseGroup: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var currencyCode: String
    var people: [Person] = []
    var expenses: [Expense] = []
    var settlements: [Settlement] = []

    var totalCents: Int { expenses.reduce(0) { $0 + $1.totalCents } }

    func total(for category: ExpenseCategory) -> Int {
        expenses.filter { $0.category == category }.reduce(0) { $0 + $1.totalCents }
    }

    func name(of personID: UUID) -> String {
        people.first { $0.id == personID }?.name ?? "Unknown"
    }

    /// People who appear in an expense or payment can't be removed without changing the math.
    func canRemove(_ personID: UUID) -> Bool {
        !expenses.contains { $0.involves(personID) }
            && !settlements.contains { $0.fromID == personID || $0.toID == personID }
    }
}

enum NameRules {
    static func cleaned(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// True when the name is non-empty and nobody else in the list already has it.
    static func canUse(_ raw: String, in people: [Person], ignoring ignoredID: UUID? = nil) -> Bool {
        let name = cleaned(raw)
        guard !name.isEmpty else { return false }
        return !people.contains {
            $0.id != ignoredID && $0.name.caseInsensitiveCompare(name) == .orderedSame
        }
    }
}
