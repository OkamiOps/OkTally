import AppKit
import Foundation
import Network

/// Fica sabendo de uma versão nova sem procurar: uma conexão aberta e parada com o servidor
/// (`Server/updates`), que o GitHub avisa quando a release sai.
///
/// Só chega um número de build, e nada é enviado sobre este Mac. Se o servidor sumir, o app
/// ainda procura ao abrir e uma vez por dia, pelo Sparkle.
@MainActor
final class ReleaseSignal {
    static let server = URL(string: "wss://oktally-updates.msant262.workers.dev/live")!

    private let onRelease: (Int) -> Void
    private let session = URLSession(configuration: .ephemeral)
    private let path = NWPathMonitor()
    private var socket: URLSessionWebSocketTask?
    private var listening: Task<Void, Never>?
    private var isOnline = false
    private var failures = 0
    private var hasStarted = false

    init(onRelease: @escaping (Int) -> Void) { self.onRelease = onRelease }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconnect() }
        }
        // Conta também a primeira conexão: o monitor diz o estado da rede assim que começa.
        path.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            Task { @MainActor in self?.networkChanged(isOnline: isOnline) }
        }
        path.start(queue: .global(qos: .utility))
    }

    private func networkChanged(isOnline: Bool) {
        self.isOnline = isOnline
        // Trocar de Wi-Fi mata a conexão sem avisar ninguém.
        if isOnline { reconnect() } else { disconnect() }
    }

    private func disconnect() {
        listening?.cancel()
        listening = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
    }

    private func reconnect() {
        disconnect()
        failures = 0
        guard isOnline else { return }
        listening = Task { [weak self] in
            while !Task.isCancelled {
                await self?.listen()
                guard !Task.isCancelled, let wait = self?.nextWait() else { return }
                try? await Task.sleep(for: wait, tolerance: wait / 4)
            }
        }
    }

    /// Volta quando a conexão cai.
    private func listen() async {
        let socket = session.webSocketTask(with: Self.server)
        self.socket = socket
        socket.resume()
        while let message = try? await socket.receive() {
            guard !Task.isCancelled else { return }
            failures = 0
            if case .string(let text) = message, let build = Int(text) { onRelease(build) }
        }
    }

    private func nextWait() -> Duration {
        failures += 1
        return Self.wait(afterFailures: failures)
    }

    /// De 30 segundos a uma hora, dobrando.
    static func wait(afterFailures failures: Int) -> Duration {
        .seconds(min(3600, 30 << min(max(failures, 1) - 1, 7)))
    }
}
