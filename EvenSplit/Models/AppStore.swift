import Combine
import Foundation

/// Holds every group and saves to a file on the device after each change.
final class AppStore: ObservableObject {
    @Published var groups: [ExpenseGroup] {
        didSet { save() }
    }
    @Published var saveError: String?

    private let fileURL: URL

    init(fileURL: URL = AppStore.defaultFileURL) {
        self.fileURL = fileURL
        self.groups = AppStore.load(from: fileURL)
    }

    static var defaultFileURL: URL {
        URL.documentsDirectory.appending(path: "groups.json")
    }

    func group(_ id: UUID) -> ExpenseGroup? {
        groups.first { $0.id == id }
    }

    func update(_ id: UUID, _ change: (inout ExpenseGroup) -> Void) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        var group = groups[index]
        change(&group)
        groups[index] = group
    }

    func saveExpense(_ expense: Expense, people: [Person], in groupID: UUID) {
        update(groupID) { group in
            group.people = people
            if let index = group.expenses.firstIndex(where: { $0.id == expense.id }) {
                group.expenses[index] = expense
            } else {
                group.expenses.append(expense)
            }
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(groups)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            saveError = "Your latest change couldn't be saved. \(error.localizedDescription)"
        }
    }

    private static func load(from url: URL) -> [ExpenseGroup] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        if let groups = try? JSONDecoder().decode([ExpenseGroup].self, from: data) { return groups }
        // Keep an unreadable file under another name instead of overwriting it.
        let backup = url.deletingPathExtension().appendingPathExtension("unreadable.json")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.moveItem(at: url, to: backup)
        return []
    }
}
