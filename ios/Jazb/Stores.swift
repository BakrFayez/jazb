import Foundation
import SwiftUI

/// User preferences (currently just the notifications toggle; language lives
/// in LanguageManager). Persisted in UserDefaults.
final class SettingsStore: ObservableObject {
    @Published var notificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(notificationsEnabled, forKey: "jazb.notifications") }
    }

    init() {
        if UserDefaults.standard.object(forKey: "jazb.notifications") == nil {
            notificationsEnabled = true   // family default: ON
        } else {
            notificationsEnabled = UserDefaults.standard.bool(forKey: "jazb.notifications")
        }
    }
}

/// Completed downloads, persisted as JSON in Application Support.
/// Deleting an entry also deletes its file.
final class HistoryStore: ObservableObject {
    @Published private(set) var entries: [HistoryEntry] = []

    private var storeURL: URL { AppFiles.supportDir.appendingPathComponent("jazb-history.json") }

    init() { load() }

    func add(_ entry: HistoryEntry) {
        entries.insert(entry, at: 0)
        save()
    }

    func remove(_ entry: HistoryEntry) {
        if let url = entry.fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        entries.removeAll { $0.id == entry.id }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let decoded = try? JSONDecoder.jazb.decode([HistoryEntry].self, from: data)
        else { return }
        entries = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder.jazb.encode(entries) else { return }
        try? data.write(to: storeURL, options: [.atomic])
    }
}

extension JSONEncoder {
    static var jazb: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
}

extension JSONDecoder {
    static var jazb: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
