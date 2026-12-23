import SpriteKit
import AppKit
import GameCore

/// 20x sped-up bird's-eye pixel replay scene with floating highlight bubbles.
public final class ReplayScene: SKScene {
    private let scenario: ScenarioPack
    private let replay: ReplayLog
    private var actorDots: [String: SKShapeNode] = [:]
    private var playbackTime: Double = 0
    private var lastUpdateTime: TimeInterval = 0
    private var lastHighlightIndex: Int = 0
    private let bubbleLayer = SKNode()
    private let flashOverlay = SKSpriteNode()
    public var onHighlight: ((String) -> Void)?

    public init(scenario: ScenarioPack, replay: ReplayLog, size: CGSize) {
        self.scenario = scenario
        self.replay = replay
        super.init(size: size)
        self.scaleMode = .aspectFit
        self.backgroundColor = PixelArtFactory.color(hex: "#0D1016")
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) not supported")
    }

    public override func didMove(to view: SKView) {
        removeAllChildren()
        let walls = VisibilitySystem.buildWallSegments(from: scenario.map)
        let ts = scenario.map.tileSize

        for room in scenario.map.rooms {
            let r = room.worldRect(tileSize: ts)
            let w = r.maxX - r.minX
            let h = r.maxY - r.minY
            let rect = SKSpriteNode(color: PixelArtFactory.color(hex: room.isBasement ? "#252B36" : "#352B26"), size: CGSize(width: w, height: h))
            rect.position = CGPoint(x: r.minX + w * 0.5, y: r.minY + h * 0.5)
            addChild(rect)

            let lbl = SKLabelNode(text: room.name)
            lbl.fontName = "Menlo-Bold"
            lbl.fontSize = 11
            lbl.fontColor = NSColor(white: 1, alpha: 0.45)
            lbl.position = CGPoint(x: r.minX + w * 0.5, y: r.maxY - 16)
            addChild(lbl)
        }

        for seg in walls {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: seg.a.x, y: seg.a.y))
            p.addLine(to: CGPoint(x: seg.b.x, y: seg.b.y))
            let wn = SKShapeNode(path: p)
            wn.strokeColor = PixelArtFactory.color(hex: "#110E0B")
            wn.lineWidth = 4
            addChild(wn)
        }

        flashOverlay.size = CGSize(width: scenario.map.worldWidth, height: scenario.map.worldHeight)
        flashOverlay.position = CGPoint(x: scenario.map.worldWidth * 0.5, y: scenario.map.worldHeight * 0.5)
        flashOverlay.color = PixelArtFactory.color(hex: "#000000", alpha: 0)
        flashOverlay.zPosition = 20
        addChild(flashOverlay)

        bubbleLayer.zPosition = 30
        addChild(bubbleLayer)

        let cam = SKCameraNode()
        cam.position = CGPoint(x: scenario.map.worldWidth * 0.5, y: scenario.map.worldHeight * 0.5)
        let scaleX = scenario.map.worldWidth / max(1, size.width)
        let scaleY = scenario.map.worldHeight / max(1, size.height)
        cam.setScale(max(scaleX, scaleY) * 1.05)
        addChild(cam)
        self.camera = cam
    }

    public override func update(_ currentTime: TimeInterval) {
        guard !replay.frames.isEmpty else { return }
        if lastUpdateTime == 0 { lastUpdateTime = currentTime }
        let dt = currentTime - lastUpdateTime
        lastUpdateTime = currentTime

        // 20x speed replay loop!
        playbackTime += dt * 20.0
        if playbackTime > replay.durationSec {
            playbackTime = 0
            lastHighlightIndex = 0
            bubbleLayer.removeAllChildren()
        }

        guard let frame = replay.frames.last(where: { $0.t <= playbackTime }) ?? replay.frames.first else { return }
        flashOverlay.color = frame.isLightning
            ? PixelArtFactory.color(hex: "#DDF0FF", alpha: 0.35)
            : (frame.isBlackout ? PixelArtFactory.color(hex: "#020305", alpha: 0.52) : .clear)

        for actor in frame.actors {
            let dot: SKShapeNode
            if let existing = actorDots[actor.playerId] {
                dot = existing
            } else {
                dot = SKShapeNode(circleOfRadius: 9)
                let isKiller = replay.killerPlayerIds.contains(actor.playerId)
                dot.fillColor = isKiller ? PixelArtFactory.color(hex: "#FF3B30") : PixelArtFactory.color(hex: "#64B5F6")
                dot.strokeColor = .white
                dot.lineWidth = 2
                dot.zPosition = 15
                addChild(dot)
                actorDots[actor.playerId] = dot
            }
            dot.position = CGPoint(x: actor.x, y: actor.y)
            dot.alpha = actor.status == .alive ? 1.0 : 0.45
        }

        while lastHighlightIndex < replay.highlights.count && replay.highlights[lastHighlightIndex].t <= playbackTime {
            let h = replay.highlights[lastHighlightIndex]
            lastHighlightIndex += 1
            onHighlight?(h.text)
            spawnBubble(text: h.text, at: CGPoint(x: h.x, y: h.y))
        }
    }

    private func spawnBubble(text: String, at point: CGPoint) {
        let lbl = SKLabelNode(text: String(text.prefix(16)))
        lbl.fontName = "Menlo-Bold"
        lbl.fontSize = 11
        lbl.fontColor = PixelArtFactory.color(hex: "#FFE082")
        lbl.position = CGPoint(x: point.x, y: point.y + 18)
        bubbleLayer.addChild(lbl)
        lbl.run(.sequence([
            .group([.moveBy(x: 0, y: 26, duration: 1.6), .fadeOut(withDuration: 1.6)]),
            .removeFromParent()
        ]))
    }
}
