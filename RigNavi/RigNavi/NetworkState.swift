import Foundation
import Network

final class NetworkState: ObservableObject, @unchecked Sendable {
    static let shared = NetworkState()

    @Published private(set) var online = true
    @Published private(set) var cellular = false
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var current = true

    var isOnline: Bool { lock.withLock { current } }

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let ok = path.status == .satisfied
            self.lock.withLock { self.current = ok }
            let cell = path.usesInterfaceType(.cellular)
            DispatchQueue.main.async {
                self.online = ok
                self.cellular = cell
            }
        }
        monitor.start(queue: DispatchQueue(label: "netz"))
    }
}
