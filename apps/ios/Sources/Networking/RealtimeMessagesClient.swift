import Foundation

extension Notification.Name {
    static let hereRealtimeMessage = Notification.Name("here.realtime.message")
}

@MainActor
final class RealtimeMessagesClient: ObservableObject {
    private var task: URLSessionWebSocketTask?

    func start(token: String) {
        guard task == nil, let url = APIClient.realtimeURL(token: token) else { return }
        let task = URLSession.shared.webSocketTask(with: url)
        self.task = task
        task.resume()
        receive()
    }

    func stop() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    private func receive() {
        task?.receive { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                if case .success(let message) = result {
                    let text: String?
                    switch message {
                    case .string(let value): text = value
                    case .data(let data): text = String(data: data, encoding: .utf8)
                    @unknown default: text = nil
                    }
                    if let text,
                       let data = text.data(using: .utf8),
                       let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       payload["type"] as? String == "message" {
                        NotificationCenter.default.post(name: .hereRealtimeMessage, object: nil, userInfo: payload)
                    }
                    self.receive()
                } else {
                    self.task = nil
                }
            }
        }
    }
}
