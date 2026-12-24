import Foundation

// MARK: - Universal Forensic Lineage & Same-Source Matching Engine (Map-Agnostic)

/// A versioned, layered physical residue carrying an origin lineage fingerprint, purity, and freshness.
public struct TraceSample: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let lineageId: String         // shared fingerprint across entities touched by the same event/source
    public let kind: String              // "blood", "fakeBlood", "soot", "oil", "powder"
    public let originActorId: String?
    public var purity: Double            // 0.0 ... 1.0 (drops when mixed/contaminated with foreign media)
    public var freshness: Double         // 0.0 ... 1.0 (decays over time, slower under high entropy)
    public var isCoveredByForgery: Bool  // true when fake media was layered on top of real residue
    public let createdAt: Double

    public init(
        id: String,
        lineageId: String,
        kind: String,
        originActorId: String?,
        purity: Double = 1.0,
        freshness: Double = 1.0,
        isCoveredByForgery: Bool = false,
        createdAt: Double
    ) {
        self.id = id
        self.lineageId = lineageId
        self.kind = kind
        self.originActorId = originActorId
        self.purity = max(0.05, min(1.0, purity))
        self.freshness = max(0.0, min(1.0, freshness))
        self.isCoveredByForgery = isCoveredByForgery
        self.createdAt = createdAt
    }

    public var freshnessStage: String {
        if freshness >= 0.68 { return "wet" }
        if freshness >= 0.34 { return "drying" }
        return "old"
    }
}

/// Abstract match result comparing residues across any two entities (player, door, item, container, fixture).
public struct LineageMatchResult: Codable, Sendable, Equatable {
    public let lineageId: String
    public let kind: String
    public let similarity: Double        // 0.0 ... 1.0
    public let isSameSource: Bool
    public let isContaminated: Bool
    public let hasHiddenLayer: Bool      // true if fake layer covers an underlying real trace
}

/// Pure forensic engine supporting layering, contamination, aging, and cross-entity same-source matching.
public enum ForensicLineageEngine {
    public static let maxLayersPerEntity: Int = 6
    private static let contaminatingKinds: Set<String> = ["soot", "oil", "powder", "fakeBlood"]

    public static func makeSample(
        lineageId: String,
        kind: String,
        originActorId: String?,
        purity: Double = 1.0,
        now: Double
    ) -> TraceSample {
        let shortId = "ts_\(lineageId.prefix(6))_\(Int((now * 100).rounded()))_\(kind.prefix(3))"
        return TraceSample(
            id: shortId,
            lineageId: lineageId,
            kind: kind,
            originActorId: originActorId,
            purity: purity,
            freshness: 1.0,
            isCoveredByForgery: false,
            createdAt: now
        )
    }

    /// Layers an incoming sample onto an entity's trace stack, computing contamination and forgery coverage.
    public static func layerSample(_ incoming: TraceSample, onto existing: [TraceSample]) -> [TraceSample] {
        var stack = existing
        var next = incoming

        // Mixing incompatible foreign media degrades sample purity (anti-forensics / accidental muddying).
        if contaminatingKinds.contains(incoming.kind) && !stack.isEmpty {
            let hasOtherKind = stack.contains { $0.kind != incoming.kind }
            if hasOtherKind {
                next.purity = max(0.18, next.purity - 0.22)
                for idx in stack.indices {
                    stack[idx].purity = max(0.15, stack[idx].purity - 0.25)
                    if incoming.kind == "fakeBlood" && stack[idx].kind == "blood" {
                        stack[idx].isCoveredByForgery = true
                    }
                }
            }
        }

        // Refresh existing identical lineage+kind layer rather than bloating the stack.
        if let idx = stack.firstIndex(where: { $0.lineageId == next.lineageId && $0.kind == next.kind }) {
            stack[idx].freshness = max(stack[idx].freshness, next.freshness)
            stack[idx].purity = min(stack[idx].purity, next.purity)
        } else {
            stack.append(next)
        }

        if stack.count > maxLayersPerEntity {
            stack.sort { $0.freshness > $1.freshness }
            stack = Array(stack.prefix(maxLayersPerEntity))
        }
        return stack
    }

    /// Checks whether any residue layer on entity A shares a physical origin lineage with entity B.
    public static func compare(samplesA: [TraceSample], samplesB: [TraceSample]) -> LineageMatchResult? {
        var best: LineageMatchResult?
        for a in samplesA {
            for b in samplesB where a.lineageId == b.lineageId && a.kind == b.kind {
                let purityFactor = min(a.purity, b.purity)
                let freshnessFactor = (a.freshness + b.freshness) * 0.5
                let hidden = a.isCoveredByForgery || b.isCoveredByForgery
                let rawSim = purityFactor * 0.65 + freshnessFactor * 0.35
                let sim = max(0.12, min(1.0, hidden ? rawSim * 0.72 : rawSim))
                let contaminated = purityFactor < 0.65
                let candidate = LineageMatchResult(
                    lineageId: a.lineageId,
                    kind: a.kind,
                    similarity: sim,
                    isSameSource: sim >= 0.42,
                    isContaminated: contaminated,
                    hasHiddenLayer: hidden
                )
                if let current = best {
                    if candidate.similarity > current.similarity {
                        best = candidate
                    }
                } else {
                    best = candidate
                }
            }
        }
        return best
    }

    /// Ages all trace layers over time (entropy slightly slows drying/cleanup so chaotic scenes linger).
    public static func stepFreshness(_ samples: [TraceSample], dt: Double, entropy: Double = 10.0) -> [TraceSample] {
        guard !samples.isEmpty, dt > 0 else { return samples }
        let entropySlowdown = 1.0 - max(0.0, min(0.32, entropy / 300.0))
        let decayRate = 0.0038 * entropySlowdown
        return samples.compactMap { s in
            var copy = s
            copy.freshness -= decayRate * dt
            guard copy.freshness >= 0.08 else { return nil }
            return copy
        }
    }
}
