import Foundation

struct Transfer: Identifiable, Hashable {
    var fromID: UUID
    var toID: UUID
    var cents: Int

    var id: String { "\(fromID)-\(toID)" }
}

enum SplitCalculator {
    /// Splits an amount evenly. When it doesn't divide exactly, the leftover cents go to
    /// different people on different expenses, so the same person isn't always rounded up.
    static func shares(totalCents: Int, among personIDs: [UUID], expenseID: UUID) -> [UUID: Int] {
        guard !personIDs.isEmpty else { return [:] }
        let count = personIDs.count
        let base = totalCents / count
        let leftover = totalCents % count
        let start = byteSum(of: expenseID) % count

        var result: [UUID: Int] = [:]
        for (index, personID) in personIDs.enumerated() {
            let position = (index - start + count) % count
            result[personID] = base + (position < leftover ? 1 : 0)
        }
        return result
    }

    static func shares(for expense: Expense) -> [UUID: Int] {
        shares(totalCents: expense.totalCents, among: expense.splitAmong, expenseID: expense.id)
    }

    static func paidTotals(in group: ExpenseGroup) -> [UUID: Int] {
        var totals: [UUID: Int] = [:]
        for expense in group.expenses {
            for payment in expense.payments {
                totals[payment.personID, default: 0] += payment.cents
            }
        }
        return totals
    }

    static func shareTotals(in group: ExpenseGroup) -> [UUID: Int] {
        var totals: [UUID: Int] = [:]
        for expense in group.expenses {
            for (personID, cents) in shares(for: expense) {
                totals[personID, default: 0] += cents
            }
        }
        return totals
    }

    /// Positive: the person is owed money. Negative: the person owes money.
    static func balances(in group: ExpenseGroup) -> [UUID: Int] {
        let paid = paidTotals(in: group)
        let share = shareTotals(in: group)
        var result: [UUID: Int] = [:]
        for person in group.people {
            result[person.id] = (paid[person.id] ?? 0) - (share[person.id] ?? 0)
        }
        for settlement in group.settlements {
            result[settlement.fromID, default: 0] += settlement.cents
            result[settlement.toID, default: 0] -= settlement.cents
        }
        return result
    }

    /// A short list of payments that brings every balance to zero. Each payment fully settles
    /// at least one person, so a group of N people never needs more than N - 1 payments.
    static func transfersToSettle(_ group: ExpenseGroup) -> [Transfer] {
        let balances = self.balances(in: group)
        var debtors: [(id: UUID, cents: Int)] = []
        var creditors: [(id: UUID, cents: Int)] = []
        for person in group.people {
            let balance = balances[person.id] ?? 0
            if balance < 0 { debtors.append((id: person.id, cents: -balance)) }
            if balance > 0 { creditors.append((id: person.id, cents: balance)) }
        }
        debtors.sort { $0.cents > $1.cents }
        creditors.sort { $0.cents > $1.cents }

        var transfers: [Transfer] = []
        var d = 0
        var c = 0
        while d < debtors.count && c < creditors.count {
            let amount = min(debtors[d].cents, creditors[c].cents)
            transfers.append(Transfer(fromID: debtors[d].id, toID: creditors[c].id, cents: amount))
            debtors[d].cents -= amount
            creditors[c].cents -= amount
            if debtors[d].cents == 0 { d += 1 }
            if creditors[c].cents == 0 { c += 1 }
        }
        return transfers
    }

    private static func byteSum(of id: UUID) -> Int {
        withUnsafeBytes(of: id.uuid) { bytes in
            var sum = 0
            for byte in bytes { sum += Int(byte) }
            return sum
        }
    }
}
