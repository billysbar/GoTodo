import Foundation

/// Reads and writes the task list as a JSON file.
struct TodoPersistence: Sendable {
    enum LoadResult: Equatable {
        /// File read and decoded.
        case loaded([TodoItem])
        /// No file yet (first launch). Start empty; saving stays enabled.
        case missing
        /// File existed but could not be decoded. It was moved aside to the
        /// given URL; start empty with saving enabled.
        case quarantined(URL)
        /// File exists but could not be read (e.g. permissions), or a corrupt
        /// file could not be moved aside. Start empty with saving DISABLED so
        /// the unreadable data is never overwritten.
        case unreadable(String)
    }

    let fileURL: URL

    /// Debug builds (e.g. run from Xcode) use their own file, so a dev build
    /// running alongside the installed app can't overwrite its data.
    static var defaultFileName: String {
        #if DEBUG
        "todos-debug.json"
        #else
        "todos.json"
        #endif
    }

    static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: "GoTodo", directoryHint: .isDirectory)
            .appending(path: defaultFileName, directoryHint: .notDirectory)
    }

    func load(now: Date = Date()) -> LoadResult {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return .missing
        } catch {
            return .unreadable(error.localizedDescription)
        }

        do {
            return .loaded(try Self.decoder.decode([TodoItem].self, from: data))
        } catch {
            let stamp = Int(now.timeIntervalSince1970)
            let directory = fileURL.deletingLastPathComponent()
            // Named after the file it came from (todos-debug.json must not
            // look like the real list), with a suffix if two land in the
            // same second.
            let base = "\(fileURL.deletingPathExtension().lastPathComponent).corrupt-\(stamp)"
            var destination = directory.appending(path: "\(base).json", directoryHint: .notDirectory)
            if FileManager.default.fileExists(atPath: destination.path) {
                destination = directory.appending(
                    path: "\(base)-\(UUID().uuidString.prefix(8)).json", directoryHint: .notDirectory)
            }
            do {
                try FileManager.default.moveItem(at: fileURL, to: destination)
                return .quarantined(destination)
            } catch {
                return .unreadable("Saved list is corrupt and could not be moved aside: \(error.localizedDescription)")
            }
        }
    }

    func save(_ items: [TodoItem]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try Self.encoder.encode(items)
        try data.write(to: fileURL, options: .atomic)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
