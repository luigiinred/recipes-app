import Foundation

/// Progress an importer reports so the interface can show what it is doing.
public enum ImportEvent: Sendable {
    /// The titles of the steps this import will go through, in order.
    case plan([String])
    case began(Int)
    case finished(Int)
    /// The step turned out not to be needed.
    case skipped(Int)
    /// What the recipe is called, as soon as that's known.
    case titled(String)
    /// The source's own words, a caption or a paragraph at a time, before the on-device model reads them.
    case source([String])
    /// An ingredient the on-device model has read so far, before the recipe is done.
    case found(String)
    /// A step it has written so far.
    case wrote(String)
    /// The whole recipe in words. Its photos may still be on their way.
    case read(Recipe)
}

/// Steps the on-device model takes, which can run for many seconds.
public enum SlowImportStep {
    static let writing = "Writing it up with the on-device model"
    static let readingPage = "Reading it with Apple Intelligence"
    public static let titles: Set<String> = [writing, readingPage]
}

public typealias ImportProgress = @Sendable (ImportEvent) -> Void
