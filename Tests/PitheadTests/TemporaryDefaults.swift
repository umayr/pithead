import Foundation
import Testing

/// Settings for one test, in a file of their own that is deleted afterwards.
final class TemporaryDefaults {
    let store: UserDefaults
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "pithead-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A suite named by a path is kept there, not in ~/Library/Preferences.
        store = try #require(UserDefaults(suiteName: folder.appending(path: "settings").path))
    }

    deinit { try? FileManager.default.removeItem(at: folder) }
}
