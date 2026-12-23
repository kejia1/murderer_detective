import Foundation
import Network
import GameCore

public final class TCPHostServer: @unchecked Sendable {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.murderdet.hostserver")
    private var connections: [String: NWConnection] = [:]
    private var decoders: [String: FrameCodec.Decoder] = [:]
    private let onPacket: @Sendable (String, ClientPacket) -> Void
    private let onDisconnect: @Sendable (String) -> Void
    private let onReady: @Sendable (UInt16) -> Void
    public private(set) var listeningPort: UInt16 = 0

    public init(
        onReady: @escaping @Sendable (UInt16) -> Void = { _ in },
        onPacket: @escaping @Sendable (String, ClientPacket) -> Void,
        onDisconnect: @escaping @Sendable (String) -> Void
    ) {
        self.onReady = onReady
        self.onPacket = onPacket
        self.onDisconnect = onDisconnect
    }

    public func start(port: UInt16 = 0, roomName: String, advertiseBonjour: Bool = true) throws {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        let nwPort: NWEndpoint.Port = (port == 0) ? .any : (NWEndpoint.Port(rawValue: port) ?? .any)
        let listener = try NWListener(using: params, on: nwPort)
        if advertiseBonjour {
            listener.service = NWListener.Service(name: roomName, type: murderDetectiveBonjourType)
        }

        listener.stateUpdateHandler = { [weak self] state in
            if case .ready = state, let actual = self?.listener?.port?.rawValue {
                self?.listeningPort = actual
                self?.onReady(actual)
            }
        }

        listener.newConnectionHandler = { [weak self] conn in
            self?.accept(conn)
        }

        self.listener = listener
        listener.start(queue: queue)
    }

    public func stop() {
        queue.sync {
            listener?.cancel()
            listener = nil
            for (_, conn) in connections {
                conn.cancel()
            }
            connections.removeAll()
            decoders.removeAll()
        }
    }

    public func send(_ packet: ServerPacket, to clientId: String) {
        guard let data = try? FrameCodec.encode(packet) else { return }
        queue.async { [weak self] in
            guard let conn = self?.connections[clientId] else { return }
            conn.send(content: data, completion: .contentProcessed { _ in })
        }
    }

    private func accept(_ conn: NWConnection) {
        let clientId = "net_\(UUID().uuidString.prefix(8))"
        connections[clientId] = conn
        decoders[clientId] = FrameCodec.Decoder()

        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.remove(clientId: clientId)
            default:
                break
            }
        }

        conn.start(queue: queue)
        receiveLoop(clientId: clientId, conn: conn)
    }

    private func receiveLoop(clientId: String, conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty, let dec = self.decoders[clientId] {
                dec.append(data)
                while let packet = try? dec.nextFrame(as: ClientPacket.self) {
                    self.onPacket(clientId, packet)
                }
            }
            if isComplete || error != nil {
                self.remove(clientId: clientId)
            } else {
                self.receiveLoop(clientId: clientId, conn: conn)
            }
        }
    }

    private func remove(clientId: String) {
        if connections.removeValue(forKey: clientId) != nil {
            decoders.removeValue(forKey: clientId)
            onDisconnect(clientId)
        }
    }
}

public final class TCPClientConnection: @unchecked Sendable {
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "com.murderdet.client")
    private let decoder = FrameCodec.Decoder()
    private let onPacket: @Sendable (ServerPacket) -> Void
    private let onStateChange: @Sendable (Bool, String?) -> Void

    public init(
        onPacket: @escaping @Sendable (ServerPacket) -> Void,
        onStateChange: @escaping @Sendable (Bool, String?) -> Void
    ) {
        self.onPacket = onPacket
        self.onStateChange = onStateChange
    }

    public func connect(host: String, port: UInt16) {
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port) ?? 47890)
        startConnection(NWConnection(to: endpoint, using: .tcp))
    }

    public func connect(endpoint: NWEndpoint) {
        startConnection(NWConnection(to: endpoint, using: .tcp))
    }

    private func startConnection(_ conn: NWConnection) {
        self.connection = conn
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.onStateChange(true, nil)
                self?.receiveLoop(conn: conn)
            case .failed(let err):
                self?.onStateChange(false, err.localizedDescription)
            case .cancelled:
                self?.onStateChange(false, "已断开连接")
            default:
                break
            }
        }
        conn.start(queue: queue)
    }

    public func send(_ packet: ClientPacket) {
        guard let data = try? FrameCodec.encode(packet) else { return }
        queue.async { [weak self] in
            self?.connection?.send(content: data, completion: .contentProcessed { _ in })
        }
    }

    public func disconnect() {
        queue.async { [weak self] in
            self?.connection?.cancel()
            self?.connection = nil
        }
    }

    private func receiveLoop(conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.decoder.append(data)
                while let packet = try? self.decoder.nextFrame(as: ServerPacket.self) {
                    self.onPacket(packet)
                }
            }
            if isComplete || error != nil {
                self.onStateChange(false, error?.localizedDescription ?? "连接已关闭")
            } else {
                self.receiveLoop(conn: conn)
            }
        }
    }
}

public final class BonjourRoomBrowser: @unchecked Sendable {
    private var browser: NWBrowser?
    private let queue = DispatchQueue(label: "com.murderdet.bonjour")
    private let onUpdate: @Sendable ([NWBrowser.Result]) -> Void

    public init(onUpdate: @escaping @Sendable ([NWBrowser.Result]) -> Void) {
        self.onUpdate = onUpdate
    }

    public func start() {
        let params = NWParameters()
        params.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: murderDetectiveBonjourType, domain: nil), using: params)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            self?.onUpdate(Array(results))
        }
        self.browser = browser
        browser.start(queue: queue)
    }

    public func stop() {
        browser?.cancel()
        browser = nil
    }
}
