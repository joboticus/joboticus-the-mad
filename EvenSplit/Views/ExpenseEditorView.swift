import SwiftUI

/// Adds a new expense or edits an existing one. Nothing is stored until Save is tapped.
struct ExpenseEditorView: View {
    let group: ExpenseGroup
    private let isNew: Bool

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var expenseID: UUID
    @State private var title: String
    @State private var amountText: String
    @State private var category: ExpenseCategory
    @State private var date: Date
    @State private var people: [Person]
    @State private var severalPayers: Bool
    @State private var payerID: UUID?
    @State private var payerAmounts: [UUID: String]
    @State private var splitAmong: Set<UUID>
    @FocusState private var amountFocused: Bool

    init(group: ExpenseGroup, expense: Expense?) {
        self.group = group
        self.isNew = expense == nil
        let payments = expense?.payments ?? []
        let code = group.currencyCode

        var amounts: [UUID: String] = [:]
        if payments.count > 1 {
            for payment in payments {
                amounts[payment.personID] = Money.editingText(payment.cents, code)
            }
        }

        _expenseID = State(initialValue: expense?.id ?? UUID())
        _title = State(initialValue: expense?.title ?? "")
        _amountText = State(initialValue: expense.map { Money.editingText($0.totalCents, code) } ?? "")
        _category = State(initialValue: expense?.category ?? .food)
        _date = State(initialValue: expense?.date ?? Date())
        _people = State(initialValue: group.people)
        _severalPayers = State(initialValue: payments.count > 1)
        _payerID = State(initialValue: payments.first?.personID)
        _payerAmounts = State(initialValue: amounts)
        _splitAmong = State(initialValue: Set(expense?.splitAmong ?? group.people.map(\.id)))
    }

    // MARK: Derived values

    private var code: String { group.currencyCode }
    private var totalCents: Int { Money.parse(amountText, code) ?? 0 }
    private var orderedSplit: [UUID] { people.map(\.id).filter { splitAmong.contains($0) } }

    private var shares: [UUID: Int] {
        SplitCalculator.shares(totalCents: totalCents, among: orderedSplit, expenseID: expenseID)
    }

    private var payments: [Payment] {
        if severalPayers {
            return people.compactMap { person in
                let cents = Money.parse(payerAmounts[person.id] ?? "", code) ?? 0
                return cents > 0 ? Payment(personID: person.id, cents: cents) : nil
            }
        }
        guard let payerID else { return [] }
        return [Payment(personID: payerID, cents: totalCents)]
    }

    private var hasUnreadablePayerAmount: Bool {
        severalPayers && people.contains { person in
            let text = payerAmounts[person.id] ?? ""
            return !text.isEmpty && Money.parse(text, code) == nil
        }
    }

    /// How much of the total hasn't been assigned to a payer yet.
    private var unassignedCents: Int {
        totalCents - payments.reduce(0) { $0 + $1.cents }
    }

    /// The next thing to fix before the expense can be saved, or nil when it's ready.
    private var problem: String? {
        if totalCents <= 0 { return amountText.isEmpty ? "Enter an amount." : "Check the amount." }
        if NameRules.cleaned(title).isEmpty { return "Enter what it was for." }
        if hasUnreadablePayerAmount { return "Check the amounts each person paid." }
        if payments.isEmpty { return "Choose who paid." }
        if unassignedCents > 0 { return "\(Money.format(unassignedCents, code)) still needs a payer." }
        if unassignedCents < 0 { return "Payers add up to \(Money.format(-unassignedCents, code)) too much." }
        if orderedSplit.isEmpty { return "Choose who to split it between." }
        return nil
    }

    // MARK: View

    var body: some View {
        NavigationStack {
            Form {
                detailsSection
                payerSection
                splitSection
                if let problem {
                    Section {
                        Label(problem, systemImage: "info.circle")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isNew ? "New expense" : "Edit expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(problem != nil)
                }
            }
            .onAppear { if isNew { amountFocused = true } }
        }
    }

    private var detailsSection: some View {
        Section {
            LabeledContent(code) {
                TextField("0", text: $amountText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.title.bold())
                    .monospacedDigit()
                    .focused($amountFocused)
                    .accessibilityLabel("Amount")
            }
            TextField("What was it for?", text: $title)
            Picker("Category", selection: $category) {
                ForEach(ExpenseCategory.allCases) { category in
                    Text(category.label).tag(category)
                }
            }
            .pickerStyle(.segmented)
            DatePicker("Date", selection: $date, displayedComponents: .date)
        }
    }

    private var payerSection: some View {
        Section("Paid by") {
            if severalPayers {
                ForEach(people) { person in
                    LabeledContent(person.name) {
                        TextField("0", text: payerAmountBinding(person.id))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .accessibilityLabel("Amount \(person.name) paid")
                    }
                }
            } else {
                Picker("Person", selection: $payerID) {
                    Text("Choose").tag(UUID?.none)
                    ForEach(people) { person in
                        Text(person.name).tag(UUID?.some(person.id))
                    }
                }
            }
            Toggle("More than one person paid", isOn: $severalPayers)
        }
    }

    private var splitSection: some View {
        Section {
            ForEach(people) { person in
                Button { toggle(person.id) } label: {
                    HStack {
                        Image(systemName: splitAmong.contains(person.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(splitAmong.contains(person.id) ? Color.accentColor : Color.secondary)
                        Text(person.name)
                        Spacer()
                        if let share = shares[person.id], totalCents > 0 {
                            Text(Money.format(share, code))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(splitAmong.contains(person.id) ? .isSelected : [])
            }
            AddPersonRow(people: people) { person in
                people.append(person)
                splitAmong.insert(person.id)
            }
        } header: {
            HStack {
                Text("Split evenly between")
                Spacer()
                Button(orderedSplit.count == people.count ? "Clear" : "Select all") {
                    splitAmong = orderedSplit.count == people.count ? [] : Set(people.map(\.id))
                }
                .font(.footnote)
                .textCase(nil)
            }
        }
    }

    // MARK: Actions

    private func payerAmountBinding(_ personID: UUID) -> Binding<String> {
        Binding(get: { payerAmounts[personID] ?? "" }, set: { payerAmounts[personID] = $0 })
    }

    private func toggle(_ personID: UUID) {
        if splitAmong.contains(personID) {
            splitAmong.remove(personID)
        } else {
            splitAmong.insert(personID)
        }
    }

    private func save() {
        guard problem == nil else { return }
        let expense = Expense(id: expenseID,
                              title: NameRules.cleaned(title),
                              category: category,
                              date: date,
                              payments: payments,
                              splitAmong: orderedSplit)
        store.saveExpense(expense, people: people, in: group.id)
        dismiss()
    }
}
