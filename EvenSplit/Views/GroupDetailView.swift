import SwiftUI

struct GroupDetailView: View {
    let groupID: UUID
    @EnvironmentObject private var store: AppStore
    @State private var tab = DetailTab.expenses
    @State private var editor: EditorTarget?
    @State private var personToRename: Person?
    @State private var newName = ""

    enum DetailTab: String, CaseIterable, Identifiable {
        case expenses = "Expenses"
        case balances = "Balances"
        case people = "People"
        var id: String { rawValue }
    }

    enum EditorTarget: Identifiable {
        case new
        case edit(Expense)

        var id: String {
            switch self {
            case .new: return "new"
            case .edit(let expense): return expense.id.uuidString
            }
        }

        var expense: Expense? {
            if case .edit(let expense) = self { return expense }
            return nil
        }
    }

    var body: some View {
        if let group = store.group(groupID) {
            content(group)
        } else {
            ContentUnavailableView("This group was deleted", systemImage: "person.3")
        }
    }

    private func content(_ group: ExpenseGroup) -> some View {
        List {
            Section {
                Picker("View", selection: $tab) {
                    ForEach(DetailTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            switch tab {
            case .expenses:
                ExpensesSections(group: group,
                                 onAdd: { editor = .new },
                                 onEdit: { editor = .edit($0) })
            case .balances:
                BalancesSections(group: group)
            case .people:
                PeopleSections(group: group) { person in
                    newName = person.name
                    personToRename = person
                }
            }
        }
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add expense", systemImage: "plus") { editor = .new }
            }
        }
        .sheet(item: $editor) { target in
            ExpenseEditorView(group: group, expense: target.expense)
        }
        .alert("Change name", isPresented: renameShown, presenting: personToRename) { person in
            TextField("Name", text: $newName)
            Button("Save") { rename(person, in: group) }
                .disabled(!NameRules.canUse(newName, in: group.people, ignoring: person.id))
            Button("Cancel", role: .cancel) {}
        }
    }

    private var renameShown: Binding<Bool> {
        Binding(get: { personToRename != nil }, set: { if !$0 { personToRename = nil } })
    }

    private func rename(_ person: Person, in group: ExpenseGroup) {
        guard NameRules.canUse(newName, in: group.people, ignoring: person.id) else { return }
        let name = NameRules.cleaned(newName)
        store.update(group.id) { draft in
            if let index = draft.people.firstIndex(where: { $0.id == person.id }) {
                draft.people[index].name = name
            }
        }
    }
}

// MARK: - Expenses

private struct ExpensesSections: View {
    let group: ExpenseGroup
    let onAdd: () -> Void
    let onEdit: (Expense) -> Void
    @EnvironmentObject private var store: AppStore

    private var sorted: [Expense] {
        group.expenses.sorted { $0.date > $1.date }
    }

    var body: some View {
        Section {
            LabeledContent("Total") {
                Text(Money.format(group.totalCents, group.currencyCode))
                    .font(.title2.bold())
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            ForEach(ExpenseCategory.allCases) { category in
                LabeledContent {
                    Text(Money.format(group.total(for: category), group.currencyCode))
                        .monospacedDigit()
                } label: {
                    Label {
                        Text(category.label)
                    } icon: {
                        Image(systemName: category.symbol).foregroundStyle(category.color)
                    }
                }
            }
        }
        Section("Expenses") {
            if sorted.isEmpty {
                Button("Add the first expense", systemImage: "plus", action: onAdd)
            }
            ForEach(sorted) { expense in
                Button { onEdit(expense) } label: {
                    ExpenseRow(expense: expense, group: group)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Delete", role: .destructive) {
                        store.update(group.id) { draft in
                            draft.expenses.removeAll { $0.id == expense.id }
                        }
                    }
                }
            }
        }
    }
}

private struct ExpenseRow: View {
    let expense: Expense
    let group: ExpenseGroup

    private var payers: String {
        expense.payments.map { group.name(of: $0.personID) }.joined(separator: " and ")
    }

    private var split: String {
        expense.splitAmong.count == group.people.count && group.people.count > 1
            ? "split with everyone"
            : "for " + expense.splitAmong.map { group.name(of: $0) }.joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: expense.category.symbol)
                .foregroundStyle(expense.category.color)
                .frame(width: 28)
                .accessibilityLabel(expense.category.label)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.title)
                Text("\(payers) paid, \(split)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(expense.date, format: .dateTime.month(.abbreviated).day())
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(Money.format(expense.totalCents, group.currencyCode))
                .monospacedDigit()
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Balances

private struct BalancesSections: View {
    let group: ExpenseGroup
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let transfers = SplitCalculator.transfersToSettle(group)
        let balances = SplitCalculator.balances(in: group)
        let paid = SplitCalculator.paidTotals(in: group)
        let shares = SplitCalculator.shareTotals(in: group)

        Section {
            if transfers.isEmpty {
                Label(group.expenses.isEmpty ? "No expenses to split yet" : "Everyone is even",
                      systemImage: "checkmark.circle")
            }
            ForEach(transfers) { transfer in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(group.name(of: transfer.fromID)) pays \(group.name(of: transfer.toID))")
                        Text(Money.format(transfer.cents, group.currencyCode))
                            .font(.headline)
                            .monospacedDigit()
                    }
                    Spacer()
                    Button("Mark paid") { record(transfer) }
                        .buttonStyle(.bordered)
                }
            }
            if !transfers.isEmpty {
                ShareLink(item: summary(transfers)) {
                    Label("Share this list", systemImage: "square.and.arrow.up")
                }
            }
        } header: {
            Text("Settle up")
        } footer: {
            if !transfers.isEmpty {
                Text("These payments make everyone even.")
            }
        }

        Section("Each person") {
            ForEach(group.people) { person in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(person.name)
                        Text("Paid \(money(paid[person.id])), share \(money(shares[person.id]))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    BalanceLabel(cents: balances[person.id] ?? 0, currencyCode: group.currencyCode)
                }
            }
        }

        if !group.settlements.isEmpty {
            Section {
                ForEach(group.settlements) { settlement in
                    LabeledContent("\(group.name(of: settlement.fromID)) paid \(group.name(of: settlement.toID))",
                                   value: money(settlement.cents))
                }
                .onDelete { offsets in
                    store.update(group.id) { $0.settlements.remove(atOffsets: offsets) }
                }
            } header: {
                Text("Payments made")
            } footer: {
                Text("Swipe left on a payment to undo it.")
            }
        }
    }

    private func money(_ cents: Int?) -> String {
        Money.format(cents ?? 0, group.currencyCode)
    }

    private func record(_ transfer: Transfer) {
        store.update(group.id) { draft in
            draft.settlements.append(Settlement(fromID: transfer.fromID, toID: transfer.toID,
                                                cents: transfer.cents, date: Date()))
        }
    }

    private func summary(_ transfers: [Transfer]) -> String {
        let lines = transfers.map {
            "\(group.name(of: $0.fromID)) pays \(group.name(of: $0.toID)) \(money($0.cents))"
        }
        return (["\(group.name): \(money(group.totalCents)) in total"] + lines).joined(separator: "\n")
    }
}

private struct BalanceLabel: View {
    let cents: Int
    let currencyCode: String

    var body: some View {
        if cents == 0 {
            Text("Even").foregroundStyle(.secondary)
        } else {
            VStack(alignment: .trailing, spacing: 2) {
                Text(cents > 0 ? "gets back" : "owes")
                    .font(.footnote)
                Text(Money.format(abs(cents), currencyCode))
                    .monospacedDigit()
            }
            .foregroundStyle(cents > 0 ? Color.accentColor : Color.red)
        }
    }
}

// MARK: - People

private struct PeopleSections: View {
    let group: ExpenseGroup
    let onRename: (Person) -> Void
    @EnvironmentObject private var store: AppStore

    var body: some View {
        Section {
            ForEach(group.people) { person in
                Button { onRename(person) } label: {
                    Text(person.name)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .deleteDisabled(!group.canRemove(person.id))
            }
            .onDelete { offsets in
                store.update(group.id) { $0.people.remove(atOffsets: offsets) }
            }
            AddPersonRow(people: group.people) { person in
                store.update(group.id) { $0.people.append(person) }
            }
        } footer: {
            Text("Tap a name to change it. Swipe left to remove someone who isn't part of any expense.")
        }
    }
}

extension ExpenseCategory {
    var color: Color {
        switch self {
        case .food: return .orange
        case .transport: return .blue
        case .others: return .purple
        }
    }
}
