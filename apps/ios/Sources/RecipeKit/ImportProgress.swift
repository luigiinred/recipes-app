import Foundation

/// Progress an importer reports so the interface can show what it is doing.
public enum ImportEvent: Sendable {
    /// The titles of the steps this import will go through, in order.
    case plan([String])
    case began(Int)
    case finished(Int)
    /// The step turned out not to be needed.
    case skipped(Int)
    /// An ingredient the on-device model has read so far, before the recipe is done.
    case found(String)
}

/// Steps the on-device model takes, which can run for many seconds.
public enum SlowImportStep {
    static let writing = "Writing it up with the on-device model"
    static let readingPage = "Reading it with Apple Intelligence"
    public static let titles: Set<String> = [writing, readingPage]
}

public typealias ImportProgress = @Sendable (ImportEvent) -> Void
