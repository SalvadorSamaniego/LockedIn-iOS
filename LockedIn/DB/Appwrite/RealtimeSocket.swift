import Foundation

/// Realtime de Appwrite: una sola conexión WebSocket con una suscripción por tabla.
/// Cuando llega un evento de una tabla, el Hub vuelve a correr las consultas que la escuchan.
/// Si la conexión se cae, se reconecta sola; si nunca conecta, la app sigue funcionando y se
/// actualiza con sus propias escrituras.
final class RealtimeSocket {
    static let shared = RealtimeSocket()

    private let queue = DispatchQueue(label: "lockedin.realtime")
    private var tables = Set<String>()
    private var task: URLSessionWebSocketTask?
    private var connected = false
    private var attempts = 0
    /// Cambia en cada conexión: los callbacks de una conexión vieja se ignoran.
    private var generation = 0

    private func channel(_ table: String) -> String { "tablesdb.\(AppwriteConfig.database).tables.\(table).rows" }

    func watch(_ table: String) {
        queue.async {
            let isNew = self.tables.insert(table).inserted
            if self.task == nil {
                self.connect()
            } else if isNew && self.connected {
                self.subscribe([table])
            }
        }
    }

    /// Al iniciar o cerrar sesión: se reconecta para usar la sesión nueva.
    func restart() {
        queue.async {
            self.task?.cancel(with: .normalClosure, reason: nil)
            self.task = nil
            self.connected = false
            if !self.tables.isEmpty { self.connect() }
        }
    }

    private func connect() {
        var url = AppwriteConfig.endpoint
            .replacingOccurrences(of: "https://", with: "wss://")
            .replacingOccurrences(of: "http://", with: "ws://")
        url += "/realtime?project=\(encodePath(AppwriteConfig.project))"
        guard let wsURL = URL(string: url) else { return }
        var req = URLRequest(url: wsURL)
        req.setValue(Http.origin, forHTTPHeaderField: "Origin")
        if let httpURL = URL(string: AppwriteConfig.endpoint), let cookies = HTTPCookieStorage.shared.cookies(for: httpURL), !cookies.isEmpty {
            HTTPCookie.requestHeaderFields(with: cookies).forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        }
        generation += 1
        let gen = generation
        let socket = Http.session.webSocketTask(with: req)
        task = socket
        socket.resume()
        receive(socket, gen)
    }

    private func send(_ object: Fields) {
        guard let task,
              let data = try? JSONSerialization.data(withJSONObject: jsonSafe(object)),
              let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { _ in }
    }

    private func subscribe(_ list: [String]) {
        let data: [Fields] = list.map { ["subscriptionId": $0, "channels": [channel($0)], "queries": [String]()] }
        send(["type": "subscribe", "data": data])
    }

    private func receive(_ socket: URLSessionWebSocketTask, _ gen: Int) {
        socket.receive { [weak self] result in
            guard let self else { return }
            self.queue.async {
                guard gen == self.generation else { return }
                switch result {
                case .success(let message):
                    if case .string(let text) = message { self.handle(text, gen) }
                    self.receive(socket, gen)
                case .failure:
                    self.dropped()
                }
            }
        }
    }

    private func handle(_ text: String, _ gen: Int) {
        guard let data = text.data(using: .utf8),
              let message = (try? JSONSerialization.jsonObject(with: data)) as? Fields else { return }
        switch message["type"] as? String {
        case "connected":
            connected = true
            attempts = 0
            if let secret = Http.sessionSecret {
                send(["type": "authentication", "data": ["session": secret]])
            }
            subscribe(Array(tables))
            heartbeat(gen)
        case "event":
            let channels = (message["data"] as? Fields)?["channels"] as? [String] ?? []
            var touched = Set<String>()
            for channel in channels {
                // tablesdb.lockedin.tables.<tabla>.rows[...]
                let parts = channel.components(separatedBy: ".")
                if parts.count >= 5, parts[0] == "tablesdb", parts[2] == "tables" { touched.insert(parts[3]) }
            }
            touched.forEach { Hub.shared.changed($0) }
        default:
            break
        }
    }

    /// Appwrite cierra las conexiones calladas: un ping cada 20 s la mantiene viva.
    private func heartbeat(_ gen: Int) {
        queue.asyncAfter(deadline: .now() + 20) {
            guard gen == self.generation, self.connected else { return }
            self.send(["type": "ping"])
            self.heartbeat(gen)
        }
    }

    private func dropped() {
        task = nil
        connected = false
        generation += 1
        guard !tables.isEmpty else { return }
        let wait: Double = attempts < 5 ? 1 : attempts < 15 ? 5 : 30
        attempts += 1
        queue.asyncAfter(deadline: .now() + wait) {
            if self.task == nil { self.connect() }
        }
    }
}
