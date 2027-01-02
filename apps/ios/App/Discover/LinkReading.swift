import Foundation
import RecipeKit

/// One link being read. Cancelling it stops the work, so nothing turns up later.
@MainActor
final class LinkReading: Identifiable {
    typealias Importer = @Sendable (URL, @escaping ImportProgress) async throws -> ImportResult

    let url: URL
    let progress = ImportProgressModel()
    private let task: Task<ImportResult, Error>

    init(_ url: URL, with read: @escaping Importer = { try await RecipeImporter.importResult(from: $0, progress: $1) }) {
        self.url = url
        let report = progress.report
        task = Task {
            let result = try await read(url, report)
            try Task.checkCancellation()
            return result
        }
    }

    func result() async throws -> ImportResult { try await task.value }
    func cancel() { task.cancel() }
}
