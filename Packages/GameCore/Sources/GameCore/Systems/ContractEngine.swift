import Foundation

// MARK: - Universal Stake-and-Breach Social Contract Engine (Map-Agnostic)

/// Any uniform chip a player can stake as collateral in a binding contract.
public enum ContractChip: Codable, Sendable, Equatable {
    case item(itemId: String, label: String)
    case credibilityStar
}

/// Abstract promise enforced automatically by the engine with zero manual moderation.
public enum ContractCondition: Codable, Sendable, Equatable {
    case voteFor(targetPlayerId: String, label: String)
    case doNotAccuse(playerId: String, label: String)
    case doNotObject(playerId: String, label: String)

    public var summary: String {
        switch self {
        case .voteFor(_, let label): return "承诺投票给 \(label)"
        case .doNotAccuse(_, let label): return "承诺本轮不指控 \(label)"
        case .doNotObject(_, let label): return "承诺不反对 \(label) 的证物"
        }
    }
}

public enum ContractStatus: String, Codable, Sendable, Equatable {
    case proposed
    case active
    case fulfilled
    case breached
    case cancelled
}

public struct UniversalContract: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let proposerId: String
    public let proposerName: String
    public let counterpartyId: String
    public let counterpartyName: String
    public let collateral: ContractChip
    public let condition: ContractCondition
    public var status: ContractStatus
    public let createdAt: Double

    public init(
        id: String,
        proposerId: String,
        proposerName: String,
        counterpartyId: String,
        counterpartyName: String,
        collateral: ContractChip,
        condition: ContractCondition,
        status: ContractStatus = .proposed,
        createdAt: Double
    ) {
        self.id = id
        self.proposerId = proposerId
        self.proposerName = proposerName
        self.counterpartyId = counterpartyId
        self.counterpartyName = counterpartyName
        self.collateral = collateral
        self.condition = condition
        self.status = status
        self.createdAt = createdAt
    }

    public var collateralSummary: String {
        switch collateral {
        case .item(_, let label): return "抵押【\(label)】"
        case .credibilityStar: return "抵押 1★ 信用"
        }
    }
}

/// Pure rule evaluator returning breached contract IDs whenever an actor votes, accuses, or objects.
public enum ContractEngine {
    public static func evaluateVoteBreaches(
        contracts: [UniversalContract],
        voterId: String,
        votedTargetId: String
    ) -> [String] {
        contracts.compactMap { c in
            guard c.status == .active, c.proposerId == voterId else { return nil }
            if case .voteFor(let expectedTarget, _) = c.condition, votedTargetId != expectedTarget {
                return c.id
            }
            return nil
        }
    }

    public static func evaluateVoteFulfilled(
        contracts: [UniversalContract],
        voterId: String,
        votedTargetId: String
    ) -> [String] {
        contracts.compactMap { c in
            guard c.status == .active, c.proposerId == voterId else { return nil }
            if case .voteFor(let expectedTarget, _) = c.condition, votedTargetId == expectedTarget {
                return c.id
            }
            return nil
        }
    }

    public static func evaluateAccusationBreaches(
        contracts: [UniversalContract],
        accuserId: String,
        targetId: String
    ) -> [String] {
        contracts.compactMap { c in
            guard c.status == .active, c.proposerId == accuserId else { return nil }
            if case .doNotAccuse(let protectedId, _) = c.condition, targetId == protectedId {
                return c.id
            }
            return nil
        }
    }

    public static func evaluateObjectionBreaches(
        contracts: [UniversalContract],
        objectorId: String,
        presenterId: String
    ) -> [String] {
        contracts.compactMap { c in
            guard c.status == .active, c.proposerId == objectorId else { return nil }
            if case .doNotObject(let protectedId, _) = c.condition, presenterId == protectedId {
                return c.id
            }
            return nil
        }
    }
}
