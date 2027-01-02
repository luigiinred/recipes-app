import Foundation
import Observation
import RecipeKit
import SwiftUI

/// When each beat of a page becoming a recipe plays. It only ever holds the picture: reading, saving, stopping and going back never ask it.
struct ImportMoment: Equatable {
    enum Phase {
        /// Nothing lies on the page yet.
        case opening
        /// The page's clutter lies over where the recipe will be.
        case paper
        /// The clutter is cut away, and the source's own words run past while the on-device model reads them.
        case tape
        /// What was in the way falls, and the recipe is underneath.
        case recipe
        /// There was no recipe, so the paper fades. A cut is only ever for a recipe.
        case nothing
        /// Everything has come to rest.
        case settled

        /// Whether the page under the paper shows.
        var isOpen: Bool { self == .recipe || self == .nothing || self == .settled }
    }

    /// The soonest the paper is cut, so a fast import never flashes past.
    static let minimum: TimeInterval = 1.6
    static let landing: TimeInterval = 0.35
    /// The soonest paper that landed for nothing leaves again.
    static let brief: TimeInterval = 1.2
    /// From the cut until every strip has left.
    static let leaving: TimeInterval = 1.6
    /// From the cut until nothing is in the way on a phone.
    static let falling: TimeInterval = 1.1
    /// From the cut until another page may take this one's place, with the paper well on its way down.
    static let passing: TimeInterval = 0.6
    static let slow: TimeInterval = 6

    let opened: Date
    /// When the on-device model began.
    var writing: Date?
    /// When the recipe's words were all there.
    var read: Date?
    /// When it ended with no recipe to show.
    var ended: Date?

    private var cut: Date? { [writing, read].compactMap { $0 }.min().map { max($0, opened + Self.minimum) } }

    /// When the recipe shows. Past the minimum, that's the moment it's read.
    var shown: Date? { read.map { max($0, opened + Self.minimum) } }

    /// When the page may move on from a reading that found nothing.
    var gone: Date? {
        guard read == nil, let ended else { return nil }
        return ended < opened + Self.landing ? ended : max(ended, opened + Self.brief)
    }

    func phase(at now: Date) -> Phase {
        if let end = shown ?? gone, now >= end { return now >= end + Self.leaving ? .settled : read == nil ? .nothing : .recipe }
        if writing != nil, let cut, now >= cut { return .tape }
        return now >= opened + Self.landing ? .paper : .opening
    }

    /// The next time the phase can change.
    func change(after now: Date) -> Date? {
        let end = shown ?? gone
        return [opened + Self.landing, cut, end, end.map { $0 + Self.leaving }].compactMap { $0 }.filter { $0 > now }.min()
    }
}

/// Plays one import's moment as the reading goes on.
@MainActor @Observable
final class ImportPlay {
    private(set) var moment: ImportMoment
    private(set) var phase: ImportMoment.Phase
    /// The source's words have run past, so there's a tape to take away.
    private(set) var hasTape = false
    /// Nothing has finished for a while.
    private(set) var isSlow = false
    let progress: ImportProgressModel
    let source: ImportSource
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var patience: Task<Void, Never>?

    init(_ progress: ImportProgressModel, source: ImportSource, at now: Date = Date()) {
        self.progress = progress
        self.source = source
        moment = ImportMoment(opened: now)
        phase = .opening
        run()
        moved()
    }

    deinit {
        clock?.cancel()
        patience?.cancel()
    }

    /// The model started on the source's words.
    func writes(at now: Date = Date()) {
        guard moment.writing == nil, moment.read == nil, moment.ended == nil else { return }
        moment.writing = now
        run()
    }

    func reads(at now: Date = Date()) {
        guard moment.read == nil, moment.ended == nil else { return }
        moment.read = now
        finish()
    }

    func ends(at now: Date = Date()) {
        guard moment.read == nil, moment.ended == nil else { return }
        moment.ended = now
        finish()
    }

    /// Something really finished, so it isn't stuck.
    func moved() {
        patience?.cancel()
        if isSlow { withAnimation(Motion.turn) { isSlow = false } }
        guard moment.read == nil, moment.ended == nil else { return }
        patience = Task { [weak self] in
            try? await Task.sleep(for: .seconds(ImportMoment.slow))
            guard !Task.isCancelled, let self else { return }
            withAnimation(Motion.turn) { self.isSlow = true }
        }
    }

    /// Waits for paper that found no recipe to leave. Throws when whoever waits has gone.
    func clears() async throws {
        guard let gone = moment.gone else { return }
        try await Task.sleep(for: .seconds(max(0, gone.timeIntervalSinceNow)))
    }

    /// Waits for the paper over a recipe to be cut, and by default to have fallen out of the way.
    func uncovers(after delay: TimeInterval = ImportMoment.falling) async throws {
        guard let shown = moment.shown else { return }
        try await Task.sleep(for: .seconds(max(0, shown.timeIntervalSinceNow + delay)))
    }

    private func finish() {
        moved()
        run()
    }

    private func run() {
        clock?.cancel()
        guard let first = step() else { return }
        clock = Task { [weak self] in
            var next: Date? = first
            while let change = next {
                try? await Task.sleep(for: .seconds(max(0.001, change.timeIntervalSinceNow)))
                guard !Task.isCancelled else { return }
                next = self?.step()
            }
        }
    }

    /// Moves to where it should be by now, and says when to look again.
    private func step() -> Date? {
        let now = Date(), next = moment.phase(at: now)
        if next != phase {
            hasTape = hasTape || next == .tape
            phase = next
        }
        return moment.change(after: now)
    }
}
