import Foundation
import GameCore

public let murderDetectiveProtocolVersion: Int = 1
public let murderDetectiveBonjourType: String = "_murderdet._tcp"

public struct ClientPacket: Codable, Sendable {
    public let version: Int
    public let seq: Int
    public let command: GameCommand

    public init(seq: Int, command: GameCommand) {
        self.version = murderDetectiveProtocolVersion
        self.seq = seq
        self.command = command
    }
}

public enum ServerPacketPayload: Codable, Sendable {
    case welcome(playerId: String, scenario: ScenarioPack)
    case snapshot(GameSnapshot)
    case toast(accepted: Bool, message: String)
    case error(message: String)
}

public struct ServerPacket: Codable, Sendable {
    public let version: Int
    public let seq: Int
    public let payload: ServerPacketPayload

    public init(seq: Int, payload: ServerPacketPayload) {
        self.version = murderDetectiveProtocolVersion
        self.seq = seq
        self.payload = payload
    }
}

public struct DiscoveredRoom: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let hostDescription: String

    public init(id: String, name: String, hostDescription: String) {
        self.id = id
        self.name = name
        self.hostDescription = hostDescription
    }
}
