import Foundation

// MARK: - Universal Bot Belief State & Theory-of-Mind Engine (Map-Agnostic)

/// Persistent subjective mental model held by one AI actor about every other player.
public struct ActorBeliefState: Codable, Sendable, Equatable {
    public var suspicionByActor: [String: Double]     // 0 ... 100
    public var trustByActor: [String: Double]         // 0 ... 100
    public var contradictionActors: Set<String>

    public init(
        suspicionByActor: [String: Double] = [:],
        trustByActor: [String: Double] = [:],
        contradictionActors: Set<String> = []
    ) {
        self.suspicionByActor = suspicionByActor
        self.trustByActor = trustByActor
        self.contradictionActors = contradictionActors
    }
}

public enum BeliefSignal: Sendable, Equatable {
    case observedSuspiciousAct(actorId: String, weight: Double)
    case lineageMatched(actorId: String, weight: Double)
    case mutatedRumorHeard(actorId: String, weight: Double)
    case contractBreached(actorId: String, weight: Double)
    case contradictionFlagged(actorId: String, weight: Double)
    case exonerated(actorId: String, weight: Double)
    case allySupported(actorId: String, weight: Double)
    case passiveDecay(dt: Double)
}

/// Pure decision & belief-update engine replacing purely stateless random bot votes.
public enum BeliefStateEngine {
    private static func clamp100(_ v: Double) -> Double {
        max(0.0, min(100.0, v))
    }

    public static func apply(_ signal: BeliefSignal, to state: ActorBeliefState, selfId: String) -> ActorBeliefState {
        var next = state
        switch signal {
        case .observedSuspiciousAct(let aid, let w) where aid != selfId:
            next.suspicionByActor[aid] = clamp100(next.suspicionByActor[aid, default: 0] + w)
            next.trustByActor[aid] = clamp100(next.trustByActor[aid, default: 50] - w * 0.6)
        case .lineageMatched(let aid, let w) where aid != selfId:
            next.suspicionByActor[aid] = clamp100(next.suspicionByActor[aid, default: 0] + w)
            next.contradictionActors.insert(aid)
        case .mutatedRumorHeard(let aid, let w) where aid != selfId:
            next.suspicionByActor[aid] = clamp100(next.suspicionByActor[aid, default: 0] + w * 0.75)
            next.trustByActor[aid] = clamp100(next.trustByActor[aid, default: 50] - w * 0.8)
        case .contractBreached(let aid, let w) where aid != selfId:
            next.suspicionByActor[aid] = clamp100(next.suspicionByActor[aid, default: 0] + w)
            next.trustByActor[aid] = clamp100(next.trustByActor[aid, default: 50] - w * 1.4)
        case .contradictionFlagged(let aid, let w) where aid != selfId:
            next.suspicionByActor[aid] = clamp100(next.suspicionByActor[aid, default: 0] + w)
            next.contradictionActors.insert(aid)
        case .exonerated(let aid, let w) where aid != selfId:
            next.suspicionByActor[aid] = clamp100(next.suspicionByActor[aid, default: 0] - w)
            next.trustByActor[aid] = clamp100(next.trustByActor[aid, default: 50] + w * 0.8)
            next.contradictionActors.remove(aid)
        case .allySupported(let aid, let w) where aid != selfId:
            next.trustByActor[aid] = clamp100(next.trustByActor[aid, default: 50] + w)
            next.suspicionByActor[aid] = clamp100(next.suspicionByActor[aid, default: 0] - w * 0.4)
        case .passiveDecay(let dt):
            let cool = max(0.0, dt) * 0.35
            for (k, v) in next.suspicionByActor {
                let decayed = max(0.0, v - cool)
                if decayed <= 0.1 {
                    next.suspicionByActor.removeValue(forKey: k)
                } else {
                    next.suspicionByActor[k] = decayed
                }
            }
        default:
            break
        }
        return next
    }

    /// Selects a strategic vote target using the bot's internal belief graph + public heat.
    /// Killer bots try to pile onto the highest-heat rival to frame them; innocents balance personal evidence & trust.
    public static func pickVoteTarget(
        isKiller: Bool,
        candidates: [String],
        belief: ActorBeliefState,
        publicSuspicion: [String: Int],
        allies: Set<String>
    ) -> (targetId: String?, confidence: Double) {
        guard !candidates.isEmpty else { return (nil, 0.0) }
        var bestId: String?
        var bestScore = -1.0

        for cid in candidates {
            let pub = Double(publicSuspicion[cid] ?? 0)
            let priv = belief.suspicionByActor[cid] ?? 0
            let trust = belief.trustByActor[cid] ?? 50
            let contraBonus = belief.contradictionActors.contains(cid) ? 22.0 : 0.0
            let allyPenalty = allies.contains(cid) ? (isKiller ? 6.0 : 20.0) : 0.0
            let score: Double
            if isKiller {
                // Frame whoever already has momentum so the crowd does the killer's dirty work!
                score = pub * 1.15 + priv * 0.30 + contraBonus * 0.5 - allyPenalty
            } else {
                // Innocents prioritize direct observations, contradictions, and distrust.
                score = priv * 1.20 + pub * 0.65 + contraBonus - (trust - 50.0) * 0.45 - allyPenalty
            }
            if score > bestScore {
                bestScore = score
                bestId = cid
            }
        }
        let confidence = max(0.0, min(1.0, bestScore / 85.0))
        return (bestId, confidence)
    }
}
