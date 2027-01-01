import CoreGraphics
import Foundation

/// How a photo piece of work ended.
enum PhotoResult: Sendable {
    case ready([PhotoSize: CGImage])
    /// The photo is still in iCloud; its download has been asked for.
    case downloading
    case missing
}

struct PhotoWork: Sendable {
    let result: PhotoResult
    /// Runs once the result is handed over, such as saving it, so nothing on screen waits for that.
    var afterwards: (@Sendable () -> Void)?
}

/// Runs a few pieces of photo work at a time: what just came on screen first, getting ready for later last.
/// Work nobody is waiting for any more is dropped before it starts.
actor PhotoQueue {
    enum Rank: Int, Comparable {
        case background, large, small
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    struct Key: Hashable {
        var id: UUID
        var stamp: Date
        /// Nil when the work makes every size from the original.
        var size: PhotoSize?
    }

    private struct Job {
        var rank: Rank
        var order: Int
        var isRunning = false
        var waiters: [Int: CheckedContinuation<PhotoResult, Never>] = [:]
        let work: @Sendable () -> PhotoWork
    }

    private let limit: Int
    private var jobs: [Key: Job] = [:]
    private var running = 0
    private var serial = 0

    init(limit: Int = max(2, min(4, ProcessInfo.processInfo.activeProcessorCount - 2))) {
        self.limit = limit
    }

    var waitingCount: Int { jobs.values.count { !$0.isRunning } }

    /// `.missing` when the caller is cancelled first.
    func run(_ key: Key, rank: Rank, work: @escaping @Sendable () -> PhotoWork) async -> PhotoResult {
        serial += 1
        let waiter = serial
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else { return continuation.resume(returning: .missing) }
                var job = jobs[key] ?? Job(rank: rank, order: waiter, work: work)
                job.rank = max(job.rank, rank)
                job.order = waiter
                job.waiters[waiter] = continuation
                jobs[key] = job
                startWaiting()
            }
        } onCancel: {
            Task { await self.cancel(waiter, of: key) }
        }
    }

    private func cancel(_ waiter: Int, of key: Key) {
        guard let continuation = jobs[key]?.waiters.removeValue(forKey: waiter) else { return }
        continuation.resume(returning: .missing)
        if let job = jobs[key], job.waiters.isEmpty, !job.isRunning { jobs[key] = nil }
    }

    private func startWaiting() {
        while running < limit,
              let (key, job) = jobs.filter({ !$0.value.isRunning }).max(by: { ($0.value.rank, $0.value.order) < ($1.value.rank, $1.value.order) }),
              job.rank > .background || running == 0 {
            jobs[key]?.isRunning = true
            running += 1
            // One priority for all: ImageIO makes decoders wait on each other, so slower background work would hold up what's on screen.
            Task.detached(priority: .userInitiated) {
                let done = job.work()
                await self.deliver(done.result, of: key)
                done.afterwards?()
                await self.finish()
            }
        }
    }

    private func deliver(_ result: PhotoResult, of key: Key) {
        guard let job = jobs.removeValue(forKey: key) else { return }
        for waiter in job.waiters.values { waiter.resume(returning: result) }
    }

    private func finish() {
        running -= 1
        startWaiting()
    }
}
