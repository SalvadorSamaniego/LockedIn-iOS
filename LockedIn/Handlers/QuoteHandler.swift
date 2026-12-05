import Foundation

/// Frases guardadas. Se quedan en el teléfono (por cuenta), la más reciente primero.
@MainActor
final class QuoteFavorites: ObservableObject {
    static let shared = QuoteFavorites()

    @Published private(set) var ids: [String] = []
    private var uid = ""

    private func key(_ uid: String) -> String { "frases_guardadas_\(uid)" }

    func load(uid: String?) {
        self.uid = uid ?? ""
        ids = uid.flatMap { UserDefaults.standard.stringArray(forKey: key($0)) } ?? []
    }

    func isSaved(_ id: String) -> Bool { ids.contains(id) }

    func toggle(_ id: String) {
        guard !uid.isEmpty else { return }
        if let i = ids.firstIndex(of: id) { ids.remove(at: i) } else { ids.insert(id, at: 0) }
        UserDefaults.standard.set(ids, forKey: key(uid))
    }

    var quotes: [DailyQuote] { ids.compactMap(DailyQuotes.byId) }
}
