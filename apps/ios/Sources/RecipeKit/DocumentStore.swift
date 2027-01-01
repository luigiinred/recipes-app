import Foundation

public struct DocumentStore<Item: LibraryDocument>: Sendable {
    public let directory: URL
    private let cache = DocumentCache<Item>()

    public init(directory: URL) {
        self.directory = directory
    }

    /// Files iCloud hasn't downloaded yet are fetched in the background and left out, so what's on this device lists without waiting.
    /// `found` gets what's been read so far, from the first file on, so a caller can show it before the rest arrive.
    /// Without `coordinated`, files are read without waiting on iCloud, for a first look at what's already on the device.
    public func list(progress: (_ done: Int, _ total: Int) -> Void = { _, _ in }, found: ([Item]) -> Void = { _ in },
                     coordinated: Bool = true) throws -> [Item] {
        try listing(progress: progress, found: found, coordinated: coordinated).items
    }

    /// `list`, plus the IDs of files that are in the library but not on this device yet.
    public func listing(progress: (_ done: Int, _ total: Int) -> Void = { _, _ in }, found: ([Item]) -> Void = { _ in },
                        coordinated: Bool = true) throws -> DocumentListing<Item> {
        try ensureDirectory()
        let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [])
            .filter { $0.pathExtension == "json" || FileIO.isPlaceholder($0) }
        let decoder = RecipeCoding.makeDecoder()
        var items: [Item] = []
        var notLocal: Set<UUID> = []
        progress(0, urls.count)
        for (index, url) in urls.enumerated() {
            defer { progress(index + 1, urls.count) }
            // Stamped before reading, so a write that lands in between is read on the next pass.
            let stamp = FileStamp(url)
            if let stamp, let known = cache.item(at: url, stamp: stamp) {
                items.append(known)
                continue
            }
            if FileIO.startDownloadIfPlaceholder(url, in: directory) || FileIO.startDownloadIfNotLocal(url) {
                if let id = FileIO.documentID(of: url) { notLocal.insert(id) }
                continue
            }
            guard let data = try? (coordinated ? FileIO.read(url) : Data(contentsOf: url)),
                  let item = try? decoder.decode(Item.self, from: data) else { continue }
            if let stamp { cache.keep(item, at: url, stamp: stamp) }
            items.append(item)
            if items.count == 1 || items.count.isMultiple(of: items.count < 50 ? 10 : 50) { found(items) }
        }
        cache.prune(keeping: urls)
        return DocumentListing(items: items, notLocal: notLocal)
    }

    public func save(_ item: Item) throws {
        try ensureDirectory()
        let url = fileURL(for: item.id)
        var data = try RecipeCoding.makeEncoder().encode(item)
        if let earlier = FileIO.readIfLocal(url) { data = UnknownFields.filling(data, from: earlier, known: Item.knownFields) }
        try FileIO.write(data, to: url)
    }

    public func delete(_ item: Item) throws {
        try FileIO.remove(fileURL(for: item.id))
    }

    public func fileURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString.lowercased()).json")
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
}

/// Remembers what each file decoded to, so listing again only reads the files that changed.
private final class DocumentCache<Item: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String: (stamp: FileStamp, item: Item)] = [:]

    func item(at url: URL, stamp: FileStamp) -> Item? {
        lock.withLock { entries[url.lastPathComponent].flatMap { $0.stamp == stamp ? $0.item : nil } }
    }

    func keep(_ item: Item, at url: URL, stamp: FileStamp) {
        lock.withLock { entries[url.lastPathComponent] = (stamp, item) }
    }

    func prune(keeping urls: [URL]) {
        lock.withLock {
            guard entries.count > urls.count else { return }
            let names = Set(urls.map(\.lastPathComponent))
            entries = entries.filter { names.contains($0.key) }
        }
    }
}

private struct FileStamp: Equatable {
    private let inode: UInt64
    private let size: Int64
    private let seconds: Int
    private let nanoseconds: Int

    init?(_ url: URL) {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        inode = UInt64(info.st_ino)
        size = Int64(info.st_size)
        seconds = info.st_mtimespec.tv_sec
        nanoseconds = info.st_mtimespec.tv_nsec
    }
}
