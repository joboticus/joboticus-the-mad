import XCTest
@testable import EvenSplit

final class EvenSplitTests: XCTestCase {
    private let ana = Person(name: "Ana")
    private let ben = Person(name: "Ben")
    private let cy = Person(name: "Cy")

    private func makeGroup(_ expenses: [Expense]) -> ExpenseGroup {
        ExpenseGroup(name: "Trip", currencyCode: "USD", people: [ana, ben, cy], expenses: expenses)
    }

    private func expense(_ payments: [(Person, Int)], split: [Person]) -> Expense {
        Expense(title: "Test", category: .food, date: Date(),
                payments: payments.map { Payment(personID: $0.0.id, cents: $0.1) },
                splitAmong: split.map(\.id))
    }

    func testDifferentPayersEndUpEven() {
        // Ana pays 90 for all three, Ben pays 30 for himself and Cy.
        let group = makeGroup([
            expense([(ana, 9000)], split: [ana, ben, cy]),
            expense([(ben, 3000)], split: [ben, cy])
        ])
        let balances = SplitCalculator.balances(in: group)
        XCTAssertEqual(balances[ana.id], 6000)
        XCTAssertEqual(balances[ben.id], -1500)
        XCTAssertEqual(balances[cy.id], -4500)

        let transfers = SplitCalculator.transfersToSettle(group)
        XCTAssertEqual(transfers, [
            Transfer(fromID: cy.id, toID: ana.id, cents: 4500),
            Transfer(fromID: ben.id, toID: ana.id, cents: 1500)
        ])
    }

    func testOneExpensePaidByTwoPeople() {
        let group = makeGroup([expense([(ana, 4000), (ben, 2000)], split: [ana, ben, cy])])
        let balances = SplitCalculator.balances(in: group)
        XCTAssertEqual(balances[ana.id], 2000)
        XCTAssertEqual(balances[ben.id], 0)
        XCTAssertEqual(balances[cy.id], -2000)
    }

    func testLeftoverCentsAreNeverLost() {
        for total in 1...200 {
            let shares = SplitCalculator.shares(totalCents: total, among: [ana.id, ben.id, cy.id], expenseID: UUID())
            XCTAssertEqual(shares.values.reduce(0, +), total)
            XCTAssertLessThanOrEqual(shares.values.max()! - shares.values.min()!, 1)
        }
    }

    func testRecordingEveryPaymentLeavesEveryoneEven() {
        var group = makeGroup([
            expense([(ana, 10001)], split: [ana, ben, cy]),
            expense([(cy, 777)], split: [ana, ben])
        ])
        for transfer in SplitCalculator.transfersToSettle(group) {
            group.settlements.append(Settlement(fromID: transfer.fromID, toID: transfer.toID,
                                                cents: transfer.cents, date: Date()))
        }
        XCTAssertTrue(SplitCalculator.balances(in: group).values.allSatisfy { $0 == 0 })
        XCTAssertTrue(SplitCalculator.transfersToSettle(group).isEmpty)
    }

    func testReadingAmounts() {
        XCTAssertEqual(Money.parse("12.5", digits: 2, separator: "."), 1250)
        XCTAssertEqual(Money.parse("1,200.05", digits: 2, separator: "."), 120005)
        XCTAssertEqual(Money.parse("12,50", digits: 2, separator: ","), 1250)
        XCTAssertEqual(Money.parse(".5", digits: 2, separator: "."), 50)
        XCTAssertEqual(Money.parse("500", digits: 0, separator: "."), 500)
        XCTAssertNil(Money.parse("12,50", digits: 2, separator: "."))
        XCTAssertNil(Money.parse("", digits: 2, separator: "."))
        XCTAssertNil(Money.parse(".", digits: 2, separator: "."))
        XCTAssertNil(Money.parse("1.234", digits: 2, separator: "."))
        XCTAssertNil(Money.parse("-5", digits: 2, separator: "."))
        XCTAssertEqual(Money.editingText(1205, digits: 2, separator: "."), "12.05")
    }

    func testDataSurvivesRelaunch() {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let group = makeGroup([expense([(ana, 100)], split: [ben])])
        AppStore(fileURL: url).groups = [group]
        let reloaded = AppStore(fileURL: url).groups
        XCTAssertEqual(reloaded.first?.id, group.id)
        XCTAssertEqual(reloaded.first?.expenses.first?.totalCents, 100)
    }
}
