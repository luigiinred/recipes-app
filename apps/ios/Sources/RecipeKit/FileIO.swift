import Foundation

enum FileIO {
    static func read(_ url: URL) throws -> Data {
        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError, byAccessor: { (url: URL) in
            result = Result { try Data(contentsOf: url) }
        })
        if let coordinationError { throw coordinationError }
        return try result.get()
    }

    /// Nil instead of waiting for iCloud when the file isn't on this device.
    static func readIfLocal(_ url: URL) -> Data? {
        isNotDownloaded(url) ? nil : try? Data(contentsOf: url)
    }

    static func write(_ data: Data, to url: URL) throws {
        var coordinationError: NSError?
        var result: Result<Void, Error> = .success(())
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError, byAccessor: { (url: URL) in
            result = Result { try data.write(to: url, options: .atomic) }
        })
        if let coordinationError { throw coordinationError }
        try result.get()
    }

    static func remove(_ url: URL) throws {
        let placeholder = placeholder(for: url)
        let isLocal = FileManager.default.fileExists(atPath: url.path)
        guard isLocal || FileManager.default.fileExists(atPath: placeholder.path) else { return }
        var coordinationError: NSError?
        var result: Result<Void, Error> = .success(())
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError, byAccessor: { (url: URL) in
            result = Result { try FileManager.default.removeItem(at: isLocal ? url : placeholder) }
        })
        if let coordinationError { throw coordinationError }
        try result.get()
    }

    private static func placeholder(for url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).icloud")
    }

    /// Whether a file is in the library, downloaded or not.
    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path) || FileManager.default.fileExists(atPath: placeholder(for: url).path)
    }

    static func isPlaceholder(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return name.hasPrefix(".") && name.hasSuffix(".icloud")
    }

    /// Asks iCloud to fetch files that are only placeholders on this device.
    static func startDownloadIfPlaceholder(_ url: URL, in directory: URL) -> Bool {
        guard isPlaceholder(url) else { return false }
        let name = url.lastPathComponent
        let real = String(name.dropFirst().dropLast(".icloud".count))
        try? FileManager.default.startDownloadingUbiquitousItem(at: directory.appendingPathComponent(real))
        return true
    }

    /// The UUID a document or image file is named after, placeholder or not.
    static func documentID(of url: URL) -> UUID? {
        var name = url.lastPathComponent
        if isPlaceholder(url) { name = String(name.dropFirst().dropLast(".icloud".count)) }
        return UUID(uuidString: (name as NSString).deletingPathExtension)
    }

    /// A Mac keeps an undownloaded iCloud file under its own name, and reading it waits for the download.
    static func startDownloadIfNotLocal(_ url: URL) -> Bool {
        guard isNotDownloaded(url) else { return false }
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        return true
    }

    private static func isNotDownloaded(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus == .notDownloaded
    }
}
