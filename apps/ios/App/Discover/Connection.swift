import Foundation
import Network

/// Whether the device can reach the internet at all.
@MainActor @Observable
final class Connection {
    static let shared = Connection()
    var isOffline = false
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { path in
            let isOffline = path.status == .unsatisfied
            Task { @MainActor in if Connection.shared.isOffline != isOffline { Connection.shared.isOffline = isOffline } }
        }
        monitor.start(queue: DispatchQueue(label: "connection"))
    }
}
