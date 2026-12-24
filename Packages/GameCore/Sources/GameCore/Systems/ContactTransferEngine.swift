import Foundation

// MARK: - Universal Entity Contact & Surface-Trace Transfer Engine (Map-Agnostic)

/// Any transferable residue/state tag attached to ANY entity (player, item, door, container, fixture).
public struct SurfaceTrace: Codable, Sendable, Equatable, Hashable {
    public let kind: String          // e.g. "blood", "fakeBlood", "soot", "oil", "powder"
    public var intensity: Double     // 0.0 ... 1.0
    public let sourceActorId: String?
    public let appliedAt: Double

    public init(kind: String, intensity: Double, sourceActorId: String? = nil, appliedAt: Double = 0) {
        self.kind = kind
        self.intensity = max(0.0, min(1.0, intensity))
        self.sourceActorId = sourceActorId
        self.appliedAt = appliedAt
    }

    public var displayName: String {
        switch kind {
        case "blood": return "血迹"
        case "fakeBlood": return "假血浆"
        case "soot": return "烟灰"
        case "oil": return "油渍"
        case "powder": return "药粉"
        default: return kind
        }
    }
}

public struct ContactTransferResult: Sendable, Equatable {
    public let updatedA: [SurfaceTrace]
    public let updatedB: [SurfaceTrace]
    public let transferredKinds: [String]
}

/// Pure, symmetric physics rule: whenever entity A touches entity B, traces flow from higher intensity to lower.
public enum ContactTransferEngine {
    public static let minPersistIntensity: Double = 0.08
    public static let maxTracesPerEntity: Int = 5

    /// Bidirectional contact exchange between any two entity trace arrays.
    public static func transfer(
        tracesA: [SurfaceTrace],
        tracesB: [SurfaceTrace],
        transferRate: Double = 0.42,
        now: Double
    ) -> ContactTransferResult {
        let rate = max(0.05, min(0.85, transferRate))
        var mapA: [String: SurfaceTrace] = Dictionary(uniqueKeysWithValues: tracesA.map { ($0.kind, $0) })
        var mapB: [String: SurfaceTrace] = Dictionary(uniqueKeysWithValues: tracesB.map { ($0.kind, $0) })
        let allKinds = Set(mapA.keys).union(mapB.keys)
        var moved: [String] = []

        for kind in allKinds.sorted() {
            let a = mapA[kind]
            let b = mapB[kind]
            let intA = a?.intensity ?? 0.0
            let intB = b?.intensity ?? 0.0
            let delta = intA - intB
            guard abs(delta) >= 0.06 else { continue }

            let flow = abs(delta) * rate
            if delta > 0 {
                // A -> B
                let nextA = intA - flow * 0.35
                let nextB = min(1.0, intB + flow)
                let src = a?.sourceActorId ?? b?.sourceActorId
                if nextA >= minPersistIntensity {
                    mapA[kind] = SurfaceTrace(kind: kind, intensity: nextA, sourceActorId: src, appliedAt: now)
                } else {
                    mapA.removeValue(forKey: kind)
                }
                if nextB >= minPersistIntensity {
                    mapB[kind] = SurfaceTrace(kind: kind, intensity: nextB, sourceActorId: src, appliedAt: now)
                    moved.append(kind)
                }
            } else {
                // B -> A
                let nextB = intB - flow * 0.35
                let nextA = min(1.0, intA + flow)
                let src = b?.sourceActorId ?? a?.sourceActorId
                if nextB >= minPersistIntensity {
                    mapB[kind] = SurfaceTrace(kind: kind, intensity: nextB, sourceActorId: src, appliedAt: now)
                } else {
                    mapB.removeValue(forKey: kind)
                }
                if nextA >= minPersistIntensity {
                    mapA[kind] = SurfaceTrace(kind: kind, intensity: nextA, sourceActorId: src, appliedAt: now)
                    moved.append(kind)
                }
            }
        }

        let sortedA = mapA.values.sorted { $0.intensity > $1.intensity }.prefix(maxTracesPerEntity)
        let sortedB = mapB.values.sorted { $0.intensity > $1.intensity }.prefix(maxTracesPerEntity)
        return ContactTransferResult(updatedA: Array(sortedA), updatedB: Array(sortedB), transferredKinds: moved)
    }

    /// Natural decay of surface traces on any entity over time.
    public static func decay(
        _ traces: [SurfaceTrace],
        dt: Double,
        decayPerSecond: Double = 0.0045
    ) -> [SurfaceTrace] {
        guard !traces.isEmpty, dt > 0 else { return traces }
        return traces.compactMap { trace in
            let next = trace.intensity - decayPerSecond * dt
            guard next >= minPersistIntensity else { return nil }
            return SurfaceTrace(kind: trace.kind, intensity: next, sourceActorId: trace.sourceActorId, appliedAt: trace.appliedAt)
        }
    }

    /// Adds or boosts a surface trace on an entity without exceeding cap.
    public static func apply(
        kind: String,
        intensity: Double,
        sourceActorId: String?,
        now: Double,
        to traces: [SurfaceTrace]
    ) -> [SurfaceTrace] {
        var map: [String: SurfaceTrace] = Dictionary(uniqueKeysWithValues: traces.map { ($0.kind, $0) })
        let existing = map[kind]?.intensity ?? 0.0
        let merged = max(existing, min(1.0, intensity))
        map[kind] = SurfaceTrace(kind: kind, intensity: merged, sourceActorId: sourceActorId ?? map[kind]?.sourceActorId, appliedAt: now)
        return Array(map.values.sorted { $0.intensity > $1.intensity }.prefix(maxTracesPerEntity))
    }

    public static func entityKey(category: String, id: String) -> String {
        "\(category):\(id)"
    }
}
