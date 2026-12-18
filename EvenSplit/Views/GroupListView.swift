import SwiftUI

struct GroupListView: View {
    @EnvironmentObject private var store: AppStore
    @State private var path: [UUID] = []
    @State private var showingNewGroup = false
    @State private var groupToDelete: ExpenseGroup?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(store.groups) { group in
                    NavigationLink(value: group.id) {
                        GroupRow(group: group)
                    }
                    .swipeActions {
                        Button("Delete") { groupToDelete = group }
                            .tint(.red)
                    }
                }
            }
            .overlay {
                if store.groups.isEmpty {
                    ContentUnavailableView {
                        Label("No groups yet", systemImage: "person.3")
                    } description: {
                        Text("Create a group for a trip, a household or a night out, then add what everyone spent.")
                    } actions: {
                        Button("Create a group") { showingNewGroup = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Groups")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New group", systemImage: "plus") { showingNewGroup = true }
                }
            }
            .navigationDestination(for: UUID.self) { groupID in
                GroupDetailView(groupID: groupID)
            }
            .sheet(isPresented: $showingNewGroup) {
                NewGroupView { group in
                    store.groups.append(group)
                    path = [group.id]
                }
            }
            .alert("Delete this group?", isPresented: deleteAlertShown, presenting: groupToDelete) { group in
                Button("Delete", role: .destructive) {
                    store.groups.removeAll { $0.id == group.id }
                }
                Button("Cancel", role: .cancel) {}
            } message: { group in
                Text("\(group.name) and all of its expenses will be removed. This can't be undone.")
            }
            .alert("Couldn't save", isPresented: saveErrorShown) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.saveError ?? "")
            }
        }
    }

    private var deleteAlertShown: Binding<Bool> {
        Binding(get: { groupToDelete != nil }, set: { if !$0 { groupToDelete = nil } })
    }

    private var saveErrorShown: Binding<Bool> {
        Binding(get: { store.saveError != nil }, set: { if !$0 { store.saveError = nil } })
    }
}

private struct GroupRow: View {
    let group: ExpenseGroup

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(group.name).font(.headline)
                Text(group.people.map(\.name).joined(separator: ", "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(Money.format(group.totalCents, group.currencyCode))
                .monospacedDigit()
        }
        .padding(.vertical, 4)
    }
}

struct NewGroupView: View {
    @Environment(\.dismiss) private var dismiss
    let onCreate: (ExpenseGroup) -> Void

    @State private var name = ""
    @State private var currencyCode = Money.deviceCurrency
    @State private var people: [Person] = []

    private var currencies: [String] {
        let device = Money.deviceCurrency
        return Money.commonCurrencies.contains(device)
            ? Money.commonCurrencies
            : [device] + Money.commonCurrencies
    }

    private var canCreate: Bool {
        !NameRules.cleaned(name).isEmpty && people.count >= 2
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Group name", text: $name)
                    Picker("Currency", selection: $currencyCode) {
                        ForEach(currencies, id: \.self) { code in
                            Text(code).tag(code)
                        }
                    }
                }
                Section {
                    ForEach(people) { person in
                        Text(person.name)
                    }
                    .onDelete { people.remove(atOffsets: $0) }
                    AddPersonRow(people: people) { people.append($0) }
                } header: {
                    Text("People")
                } footer: {
                    Text("Add at least two people. You can add more later.")
                }
            }
            .navigationTitle("New group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        onCreate(ExpenseGroup(name: NameRules.cleaned(name),
                                              currencyCode: currencyCode,
                                              people: people))
                        dismiss()
                    }
                    .disabled(!canCreate)
                }
            }
        }
    }
}

/// A name field with an Add button. Used wherever someone can be added.
struct AddPersonRow: View {
    let people: [Person]
    let onAdd: (Person) -> Void

    @State private var name = ""
    @FocusState private var focused: Bool

    private var isDuplicate: Bool {
        !NameRules.cleaned(name).isEmpty && !NameRules.canUse(name, in: people)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Add a name", text: $name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($focused)
                    .onSubmit(add)
                Button("Add", action: add)
                    .buttonStyle(.borderless)
                    .disabled(!NameRules.canUse(name, in: people))
            }
            if isDuplicate {
                Text("That name is already in the group.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private func add() {
        guard NameRules.canUse(name, in: people) else { return }
        onAdd(Person(name: NameRules.cleaned(name)))
        name = ""
        focused = true
    }
}

#Preview {
    GroupListView()
        .environmentObject(AppStore(fileURL: URL.temporaryDirectory.appending(path: "preview.json")))
}
