import Foundation

public struct Segment2D: Codable, Sendable, Equatable {
    public let a: Point2D
    public let b: Point2D

    public init(a: Point2D, b: Point2D) {
        self.a = a
        self.b = b
    }
}

public enum VisibilitySystem {
    /// Extracts exterior & interior wall segments from map room rects, leaving openings for doorways.
    public static func buildWallSegments(from map: MapDef) -> [Segment2D] {
        var segments: [Segment2D] = []
        let ts = map.tileSize

        for room in map.rooms {
            let r = room.worldRect(tileSize: ts)
            // Bottom edge (y = minY)
            segments.append(contentsOf: splitHorizontalEdge(y: r.minY, minX: r.minX, maxX: r.maxX, doors: map.doors))
            // Top edge (y = maxY)
            segments.append(contentsOf: splitHorizontalEdge(y: r.maxY, minX: r.minX, maxX: r.maxX, doors: map.doors))
            // Left edge (x = minX)
            segments.append(contentsOf: splitVerticalEdge(x: r.minX, minY: r.minY, maxY: r.maxY, doors: map.doors))
            // Right edge (x = maxX)
            segments.append(contentsOf: splitVerticalEdge(x: r.maxX, minY: r.minY, maxY: r.maxY, doors: map.doors))
        }
        return segments
    }

    private static func splitHorizontalEdge(y: Double, minX: Double, maxX: Double, doors: [DoorDef]) -> [Segment2D] {
        let tolerance = 18.0
        var cuts: [(Double, Double)] = []
        for d in doors where d.isHorizontal {
            if abs(d.y - y) <= tolerance {
                let lo = max(minX, d.x - d.width * 0.5)
                let hi = min(maxX, d.x + d.width * 0.5)
                if hi > lo { cuts.append((lo, hi)) }
            }
        }
        return subtractIntervals(start: minX, end: maxX, cuts: cuts).map {
            Segment2D(a: Point2D(x: $0.0, y: y), b: Point2D(x: $0.1, y: y))
        }
    }

    private static func splitVerticalEdge(x: Double, minY: Double, maxY: Double, doors: [DoorDef]) -> [Segment2D] {
        let tolerance = 18.0
        var cuts: [(Double, Double)] = []
        for d in doors where !d.isHorizontal {
            if abs(d.x - x) <= tolerance {
                let lo = max(minY, d.y - d.height * 0.5)
                let hi = min(maxY, d.y + d.height * 0.5)
                if hi > lo { cuts.append((lo, hi)) }
            }
        }
        return subtractIntervals(start: minY, end: maxY, cuts: cuts).map {
            Segment2D(a: Point2D(x: x, y: $0.0), b: Point2D(x: x, y: $0.1))
        }
    }

    private static func subtractIntervals(start: Double, end: Double, cuts: [(Double, Double)]) -> [(Double, Double)] {
        guard !cuts.isEmpty else { return [(start, end)] }
        let sorted = cuts.sorted { $0.0 < $1.0 }
        var result: [(Double, Double)] = []
        var cursor = start
        for cut in sorted {
            if cut.0 > cursor + 1.0 {
                result.append((cursor, cut.0))
            }
            cursor = max(cursor, cut.1)
        }
        if cursor < end - 1.0 {
            result.append((cursor, end))
        }
        return result
    }

    // MARK: - Directional Vision Cone & Dynamic Door Occlusion

    public static let defaultHalfConeRadians: Double = (Double.pi * 62.0) / 180.0
    public static let defaultPeripheralRadius: Double = 68.0

    /// Returns the world-space occlusion segment spanning a doorway when shut/locked.
    public static func doorSegment(for door: DoorDef) -> Segment2D {
        if door.isHorizontal {
            return Segment2D(
                a: Point2D(x: door.x - door.width * 0.5, y: door.y),
                b: Point2D(x: door.x + door.width * 0.5, y: door.y)
            )
        } else {
            return Segment2D(
                a: Point2D(x: door.x, y: door.y - door.height * 0.5),
                b: Point2D(x: door.x, y: door.y + door.height * 0.5)
            )
        }
    }

    /// Combines static room walls with currently locked doors so shut doors dynamically block sight rays.
    public static func dynamicWallSegments(
        staticWalls: [Segment2D],
        doors: [DoorDef],
        doorStates: [String: DoorState]
    ) -> [Segment2D] {
        var combined = staticWalls
        for d in doors where doorStates[d.id]?.isLocked == true {
            combined.append(doorSegment(for: d))
        }
        return combined
    }

    /// Computes effective sight reach along a ray angle relative to `facingAngle`:
    /// full `maxRadius` inside the forward cone, smoothly tapering to `peripheralRadius` behind the actor.
    public static func effectiveRange(
        facingAngle: Double,
        rayAngle: Double,
        maxRadius: Double,
        halfConeRadians: Double = defaultHalfConeRadians,
        peripheralRadius: Double = defaultPeripheralRadius
    ) -> Double {
        var delta = rayAngle - facingAngle
        while delta > Double.pi { delta -= Double.pi * 2.0 }
        while delta < -Double.pi { delta += Double.pi * 2.0 }
        let absDelta = abs(delta)
        let backCap = min(maxRadius, peripheralRadius)
        if absDelta <= halfConeRadians { return maxRadius }
        let taperSpan = 0.42
        if absDelta <= halfConeRadians + taperSpan {
            let t = (absDelta - halfConeRadians) / taperSpan
            return maxRadius + (backCap - maxRadius) * t
        }
        return backCap
    }

    /// Returns true if line segment from `origin` to `target` is unobstructed and within `radius`.
    public static func hasLineOfSight(
        from origin: Point2D,
        to target: Point2D,
        maxRadius: Double,
        walls: [Segment2D]
    ) -> Bool {
        let dist = origin.distance(to: target)
        if dist > maxRadius { return false }
        if dist < 1.0 { return true }
        for wall in walls {
            if segmentsIntersect(origin, target, wall.a, wall.b) {
                return false
            }
        }
        return true
    }

    /// Facing-aware LOS check using a wide forward vision cone and small rear blind-spot radius.
    public static func hasLineOfSight(
        from origin: Point2D,
        to target: Point2D,
        maxRadius: Double,
        walls: [Segment2D],
        facingAngle: Double,
        halfConeRadians: Double = defaultHalfConeRadians,
        peripheralRadius: Double = defaultPeripheralRadius
    ) -> Bool {
        let dist = origin.distance(to: target)
        if dist < 1.0 { return true }
        let rayAngle = atan2(target.y - origin.y, target.x - origin.x)
        let reach = effectiveRange(
            facingAngle: facingAngle,
            rayAngle: rayAngle,
            maxRadius: maxRadius,
            halfConeRadians: halfConeRadians,
            peripheralRadius: peripheralRadius
        )
        if dist > reach { return false }
        for wall in walls {
            if segmentsIntersect(origin, target, wall.a, wall.b) {
                return false
            }
        }
        return true
    }

    /// Builds an approximate radial visibility polygon for SpriteKit flashlight fog rendering.
    public static func computeVisibilityPolygon(
        origin: Point2D,
        radius: Double,
        walls: [Segment2D],
        rayCount: Int = 72
    ) -> [Point2D] {
        var pts: [Point2D] = []
        pts.reserveCapacity(rayCount)
        let step = (Double.pi * 2.0) / Double(rayCount)
        for i in 0..<rayCount {
            let angle = Double(i) * step
            let dx = cos(angle)
            let dy = sin(angle)
            var bestT = radius
            for wall in walls {
                if let t = raySegmentDistance(ox: origin.x, oy: origin.y, dx: dx, dy: dy, seg: wall), t < bestT {
                    bestT = t
                }
            }
            pts.append(Point2D(x: origin.x + dx * bestT, y: origin.y + dy * bestT))
        }
        return pts
    }

    /// Builds a directional cone + rear blind-spot visibility polygon clipped against dynamic walls/locked doors.
    public static func computeVisibilityPolygon(
        origin: Point2D,
        radius: Double,
        walls: [Segment2D],
        rayCount: Int = 72,
        facingAngle: Double,
        halfConeRadians: Double = defaultHalfConeRadians,
        peripheralRadius: Double = defaultPeripheralRadius
    ) -> [Point2D] {
        var pts: [Point2D] = []
        pts.reserveCapacity(rayCount)
        let step = (Double.pi * 2.0) / Double(rayCount)
        for i in 0..<rayCount {
            let angle = Double(i) * step
            let dx = cos(angle)
            let dy = sin(angle)
            var bestT = effectiveRange(
                facingAngle: facingAngle,
                rayAngle: angle,
                maxRadius: radius,
                halfConeRadians: halfConeRadians,
                peripheralRadius: peripheralRadius
            )
            for wall in walls {
                if let t = raySegmentDistance(ox: origin.x, oy: origin.y, dx: dx, dy: dy, seg: wall), t < bestT {
                    bestT = t
                }
            }
            pts.append(Point2D(x: origin.x + dx * bestT, y: origin.y + dy * bestT))
        }
        return pts
    }

    public static func raySegmentDistance(
        ox: Double, oy: Double, dx: Double, dy: Double, seg: Segment2D
    ) -> Double? {
        let vx = seg.b.x - seg.a.x
        let vy = seg.b.y - seg.a.y
        let denom = dx * vy - dy * vx
        if abs(denom) < 1e-8 { return nil }
        let wx = seg.a.x - ox
        let wy = seg.a.y - oy
        let t = (wx * vy - wy * vx) / denom
        let u = (wx * dy - wy * dx) / denom
        if t >= 0, u >= 0, u <= 1 {
            return t
        }
        return nil
    }

    private static func segmentsIntersect(_ p1: Point2D, _ p2: Point2D, _ p3: Point2D, _ p4: Point2D) -> Bool {
        func cross(_ o: Point2D, _ a: Point2D, _ b: Point2D) -> Double {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        let d1 = cross(p3, p4, p1)
        let d2 = cross(p3, p4, p2)
        let d3 = cross(p1, p2, p3)
        let d4 = cross(p1, p2, p4)
        if ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0)) {
            return true
        }
        return false
    }
}
