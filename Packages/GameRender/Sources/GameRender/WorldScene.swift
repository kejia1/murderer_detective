import SpriteKit
import AppKit
import GameCore

public final class WorldScene: SKScene {
    private let scenario: ScenarioPack
    private let walls: [Segment2D]
    private var localPlayerId: String?
    private var latestSnapshot: GameSnapshot?
    private var speakingPlayerIds: Set<String> = []

    private let mapLayer = SKNode()
    private let decalLayer = SKNode()
    private let itemLayer = SKNode()
    private let actorLayer = SKNode()
    private let fogLayer = SKNode()
    private let silhouetteLayer = SKNode()
    private let paperPlaneLayer = SKNode()
    private let rippleLayer = SKNode()
    private let allyLineNode = SKShapeNode()
    private let slingshotLineNode = SKShapeNode()
    private let viewfinderNode = SKNode()
    private let guidanceLayer = SKNode()
    private let worldCamera = SKCameraNode()

    private var doorNodes: [String: SKSpriteNode] = [:]
    private var doorTugBars: [String: SKNode] = [:]
    private var planeNodes: [String: SKNode] = [:]
    private var rippleNodes: [Int: SKNode] = [:]
    private let soundEdgeLayer = SKNode()
    private var soundEdgeArcs: [Int: SKShapeNode] = [:]
    private var actorNodes: [String: SKNode] = [:]
    private var itemNodes: [String: SKSpriteNode] = [:]
    private var renderedDecalIDs: Set<Int> = []
    private var fogShapeNode = SKShapeNode()
    private var lightningOverlay = SKSpriteNode()
    private var roomLabels: [SKLabelNode] = []

    // Private Task Guidance & In-World Prompt Nodes (visible ONLY to local player!)
    private let targetBeaconNode = SKShapeNode(circleOfRadius: 22)
    private let targetBadgeLabel = SKLabelNode()
    private let guideArrowContainer = SKNode()
    private let guideArrowNode = SKShapeNode()
    private let guideDistanceLabel = SKLabelNode()
    private let promptBgNode = SKShapeNode()
    private let promptLabel = SKLabelNode()
    private let progressBgNode = SKShapeNode()
    private let progressFillNode = SKSpriteNode()
    private let progressStatusLabel = SKLabelNode()
    private let channelArcNode = SKShapeNode()
    private let memoryEchoLayer = SKNode()
    private var echoPulseBoostUntil: TimeInterval = 0
    private let traceRingNode = SKNode()
    private var traceRingTarget: (cat: String, id: String, pos: CGPoint)?

    // Sleek camera-attached private mini-map (shows layout + ONLY self + own task dot!)
    private let miniMapNode = SKNode()
    private let miniMapSelfDot = SKShapeNode(circleOfRadius: 3.5)
    private let miniMapTaskDot = SKShapeNode(circleOfRadius: 4.0)
    private let miniMapWidth: CGFloat = 176
    private var miniMapScale: CGFloat = 0.11

    // Atmospheric rain overlay + SFX edge detectors
    private let rainLayer = SKNode()
    private var rainDrops: [SKSpriteNode] = []
    private var wasLightning = false
    private var wasWitnessPaused = false
    private var wasObjectiveDone = false
    private var prevLeverageCount = 0
    private var prevTaskProgress: Double = 0
    private var wasSpooked = false
    private let cameraFlashOverlay = SKSpriteNode(color: .white, size: CGSize(width: 2400, height: 1800))
    private let entropyMoodOverlay = SKSpriteNode(color: SKColor(calibratedRed: 0.65, green: 0.14, blue: 0.08, alpha: 1.0), size: CGSize(width: 2400, height: 1800))
    private let stressPulseOverlay = SKSpriteNode(color: SKColor(calibratedRed: 0.85, green: 0.08, blue: 0.18, alpha: 1.0), size: CGSize(width: 2400, height: 1800))

    public var onSnapPhoto: (() -> Void)?
    public var onSnapPhotoAimed: ((Double, Double) -> Void)?
    public var onScrubDecal: ((Int, Double) -> Void)?
    public var onGhostSlingshot: ((Double, Double) -> Void)?
    public var onGhostDoorTug: ((String, Bool) -> Void)?
    public var onConfrontDemand: (() -> Void)?
    public var onConfrontForgive: (() -> Void)?
    public var onProposePact: (() -> Void)?
    public var onFakeShoeCover: (() -> Void)?
    public var onGhostBoo: (() -> Void)?
    public var onTossDistraction: ((Double, Double) -> Void)?
    public var onClickPickupItem: ((String) -> Void)?
    public var onClickTakeFromContainer: ((String, String) -> Void)?
    public var onClickDoor: ((String, Bool) -> Void)?
    public var onClickFixture: ((FixtureDef) -> Void)?
    public var onInspectTraces: ((String, String) -> Void)?
    public var onScrubTraces: ((String, String) -> Void)?
    public var onCompareLineage: ((String, String, String, String) -> Void)?
    public var onViewfinderChanged: ((Bool) -> Void)?

    // Hover frame + physical prompt cue
    private let hoverBoxNode = SKShapeNode()
    private let hoverLabelNode = SKLabelNode(fontNamed: "Menlo-Bold")

    // Direct mouse interaction state
    public var isViewfinderActive: Bool = false {
        didSet {
            viewfinderNode.isHidden = !isViewfinderActive
            onViewfinderChanged?(isViewfinderActive)
        }
    }
    private var isPullingSlingshot: Bool = false
    private var tuggingDoorId: String? = nil
    private var lastScrubTime: TimeInterval = 0
    private var lastMouseWorld: CGPoint = .zero
    private var scrubLastPoint: CGPoint? = nil

    // Input state
    private var pressedKeys: Set<UInt16> = []
    private var moveTimer: TimeInterval = 0
    private var lastMoveLogTime: TimeInterval = 0
    nonisolated(unsafe) private var keyDownMonitor: Any?
    nonisolated(unsafe) private var keyUpMonitor: Any?
    public var onMoveInput: ((Double, Double) -> Void)?
    public var onPrimaryAction: (() -> Void)?
    public var onHideToggle: (() -> Void)?
    public var onLockDoor: (() -> Void)?
    public var onWipeSelf: (() -> Void)?
    public var onPlantPocket: (() -> Void)?
    public var onKillNearest: (() -> Void)?
    public var onRingBell: (() -> Void)?
    public var onCancelTask: (() -> Void)?
    public var onToggleMic: (() -> Void)?
    public var onSetFacing: ((Double) -> Void)?
    private var lastSentFacingTime: TimeInterval = 0
    private var lastSentFacingAngle: Double = 0

    private var actorTextureCache: [String: SKTexture] = [:]

    public init(scenario: ScenarioPack, size: CGSize) {
        self.scenario = scenario
        self.walls = VisibilitySystem.buildWallSegments(from: scenario.map)
        super.init(size: size)
        self.scaleMode = .resizeFill
        self.isUserInteractionEnabled = true
        self.backgroundColor = PixelArtFactory.color(hex: "#0D1016")
    }

    deinit {
        if let m = keyDownMonitor {
            NSEvent.removeMonitor(m)
        }
        if let m = keyUpMonitor {
            NSEvent.removeMonitor(m)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) not supported")
    }

    public override func didMove(to view: SKView) {
        removeAllChildren()
        addChild(mapLayer)
        addChild(decalLayer)
        addChild(itemLayer)
        addChild(actorLayer)
        addChild(fogLayer)
        addChild(silhouetteLayer)
        paperPlaneLayer.zPosition = 66
        addChild(paperPlaneLayer)
        rippleLayer.zPosition = 65
        addChild(rippleLayer)
        allyLineNode.strokeColor = PixelArtFactory.color(hex: "#69F0AE", alpha: 0.45)
        allyLineNode.lineWidth = 1.6
        allyLineNode.zPosition = 64
        addChild(allyLineNode)
        slingshotLineNode.strokeColor = PixelArtFactory.color(hex: "#EA80FC", alpha: 0.92)
        slingshotLineNode.lineWidth = 2.6
        slingshotLineNode.zPosition = 76
        slingshotLineNode.isHidden = true
        addChild(slingshotLineNode)
        buildViewfinderNode()
        addChild(guidanceLayer)
        addChild(worldCamera)
        self.camera = worldCamera

        buildStaticManor()
        buildPrivateGuidanceNodes()
        buildMiniMap()
        buildRainOverlay()

        hoverBoxNode.strokeColor = PixelArtFactory.color(hex: "#FFD54F", alpha: 0.92)
        hoverBoxNode.fillColor = PixelArtFactory.color(hex: "#FFD54F", alpha: 0.08)
        hoverBoxNode.lineWidth = 1.6
        hoverBoxNode.zPosition = 79
        hoverBoxNode.isHidden = true
        hoverLabelNode.fontSize = 10
        hoverLabelNode.fontColor = PixelArtFactory.color(hex: "#FFE082")
        hoverLabelNode.verticalAlignmentMode = .bottom
        hoverLabelNode.position = CGPoint(x: 0, y: 20)
        hoverBoxNode.addChild(hoverLabelNode)
        guidanceLayer.addChild(hoverBoxNode)

        channelArcNode.lineWidth = 4.0
        channelArcNode.lineCap = .round
        channelArcNode.strokeColor = PixelArtFactory.color(hex: "#26C6DA", alpha: 0.95)
        channelArcNode.fillColor = .clear
        channelArcNode.zPosition = 82
        channelArcNode.isHidden = true
        guidanceLayer.addChild(channelArcNode)

        memoryEchoLayer.zPosition = 58
        addChild(memoryEchoLayer)

        traceRingNode.zPosition = 86
        traceRingNode.isHidden = true
        buildTraceRingButtons()
        guidanceLayer.addChild(traceRingNode)

        cameraFlashOverlay.alpha = 0
        cameraFlashOverlay.zPosition = 98
        worldCamera.addChild(cameraFlashOverlay)

        entropyMoodOverlay.alpha = 0
        entropyMoodOverlay.zPosition = 90
        worldCamera.addChild(entropyMoodOverlay)

        stressPulseOverlay.alpha = 0
        stressPulseOverlay.zPosition = 91
        worldCamera.addChild(stressPulseOverlay)

        fogShapeNode.strokeColor = .clear
        fogShapeNode.fillColor = NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.06, alpha: 0.78)
        fogShapeNode.zPosition = 50
        fogLayer.addChild(fogShapeNode)

        lightningOverlay = SKSpriteNode(
            color: PixelArtFactory.color(hex: "#DDF0FF", alpha: 0.0),
            size: CGSize(width: scenario.map.worldWidth * 2, height: scenario.map.worldHeight * 2)
        )
        lightningOverlay.position = CGPoint(x: scenario.map.worldWidth * 0.5, y: scenario.map.worldHeight * 0.5)
        lightningOverlay.zPosition = 60
        fogLayer.addChild(lightningOverlay)

        soundEdgeLayer.zPosition = 93
        worldCamera.addChild(soundEdgeLayer)

        worldCamera.setScale(0.72)
        positionMiniMap()
        installKeyboardMonitors()
        GameLogger.shared.info("RENDER", "WorldScene didMove完成，地图尺寸=\(Int(scenario.map.worldWidth))x\(Int(scenario.map.worldHeight))，已安装全局键盘监听器")
    }

    public override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        positionMiniMap()
    }

    private func buildMiniMap() {
        miniMapNode.removeAllChildren()
        miniMapNode.zPosition = 90
        let scale = miniMapWidth / CGFloat(max(1.0, scenario.map.worldWidth))
        miniMapScale = scale
        let mapH = CGFloat(scenario.map.worldHeight) * scale

        let bg = SKShapeNode(rect: CGRect(x: -6, y: -6, width: miniMapWidth + 12, height: mapH + 22), cornerRadius: 6)
        bg.fillColor = NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.08, alpha: 0.82)
        bg.strokeColor = PixelArtFactory.color(hex: "#D7B96B", alpha: 0.65)
        bg.lineWidth = 1.5
        miniMapNode.addChild(bg)

        let title = SKLabelNode(text: "小地图（仅显示自己与任务）")
        title.fontName = "Menlo-Bold"
        title.fontSize = 7.5
        title.fontColor = PixelArtFactory.color(hex: "#FFE082", alpha: 0.9)
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: 0, y: mapH + 4)
        miniMapNode.addChild(title)

        let ts = scenario.map.tileSize
        for room in scenario.map.rooms {
            let r = room.worldRect(tileSize: ts)
            let rect = CGRect(
                x: CGFloat(r.minX) * scale,
                y: CGFloat(r.minY) * scale,
                width: CGFloat(r.maxX - r.minX) * scale,
                height: CGFloat(r.maxY - r.minY) * scale
            )
            let node = SKShapeNode(rect: rect)
            node.fillColor = room.isBasement
                ? PixelArtFactory.color(hex: "#263238", alpha: 0.9)
                : PixelArtFactory.color(hex: "#3E342E", alpha: 0.85)
            node.strokeColor = PixelArtFactory.color(hex: "#908172", alpha: 0.7)
            node.lineWidth = 0.8
            miniMapNode.addChild(node)
        }

        miniMapTaskDot.fillColor = PixelArtFactory.color(hex: "#FFD54F")
        miniMapTaskDot.strokeColor = .white
        miniMapTaskDot.lineWidth = 1
        miniMapTaskDot.zPosition = 92
        miniMapTaskDot.isHidden = true
        miniMapNode.addChild(miniMapTaskDot)

        miniMapSelfDot.fillColor = PixelArtFactory.color(hex: "#4FC3F7")
        miniMapSelfDot.strokeColor = .white
        miniMapSelfDot.lineWidth = 1
        miniMapSelfDot.zPosition = 93
        miniMapSelfDot.isHidden = true
        miniMapNode.addChild(miniMapSelfDot)

        worldCamera.addChild(miniMapNode)
    }

    private func buildRainOverlay() {
        rainLayer.removeAllChildren()
        rainDrops.removeAll()
        rainLayer.zPosition = 70
        for _ in 0..<28 {
            let drop = SKSpriteNode(
                color: PixelArtFactory.color(hex: "#B0D4F1", alpha: CGFloat.random(in: 0.12...0.28)),
                size: CGSize(width: 1.5, height: CGFloat.random(in: 14...26))
            )
            drop.zRotation = -0.28
            drop.position = CGPoint(
                x: CGFloat.random(in: -560...560),
                y: CGFloat.random(in: -380...380)
            )
            rainLayer.addChild(drop)
            rainDrops.append(drop)
        }
        worldCamera.addChild(rainLayer)
    }

    private func updateRain() {
        for drop in rainDrops {
            drop.position.x -= 4.2
            drop.position.y -= 14.5
            if drop.position.y < -400 || drop.position.x < -580 {
                drop.position.x = CGFloat.random(in: -480...620)
                drop.position.y = CGFloat.random(in: 360...440)
            }
        }
    }

    private func positionMiniMap() {
        let mapH = CGFloat(scenario.map.worldHeight) * miniMapScale
        let halfW = size.width * 0.5 * worldCamera.xScale
        let halfH = size.height * 0.5 * worldCamera.yScale
        miniMapNode.setScale(worldCamera.xScale)
        miniMapNode.position = CGPoint(
            x: halfW - (miniMapWidth + 16) * worldCamera.xScale,
            y: halfH - (mapH + 28) * worldCamera.yScale
        )
    }

    public override func willMove(from view: SKView) {
        super.willMove(from: view)
        removeKeyboardMonitors()
    }

    private func installKeyboardMonitors() {
        removeKeyboardMonitors()
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if self.isTypingInTextField() { return event }
            let handled = self.handleKeyDownEvent(event)
            return handled ? nil : event
        }
        keyUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] event in
            guard let self else { return event }
            if self.isTypingInTextField() { return event }
            let handled = self.handleKeyUpEvent(event)
            return handled ? nil : event
        }
    }

    private func removeKeyboardMonitors() {
        if let m = keyDownMonitor {
            NSEvent.removeMonitor(m)
            keyDownMonitor = nil
        }
        if let m = keyUpMonitor {
            NSEvent.removeMonitor(m)
            keyUpMonitor = nil
        }
        pressedKeys.removeAll()
    }

    private func isTypingInTextField() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }

    public func updateState(snapshot: GameSnapshot, localPlayerId: String?, speakingPlayerIds: Set<String> = []) {
        if let prevPhase = latestSnapshot?.phase, prevPhase != snapshot.phase {
            GameLogger.shared.info("RENDER", "场景阶段切换: \(prevPhase.rawValue) -> \(snapshot.phase.rawValue)")
            if snapshot.phase == .roundtable {
                SoundManager.shared.play(.bell, volume: 0.72)
            }
            if snapshot.phase != .freeRoam {
                pressedKeys.removeAll()
            }
        }
        // Edge-triggered atmospheric & stealth SFX!
        if snapshot.isLightningFlash && !wasLightning {
            SoundManager.shared.play(.thunder, volume: 0.85)
        }
        wasLightning = snapshot.isLightningFlash

        let nowPaused = snapshot.activeTaskProgress?.isPausedByWitness ?? false
        if nowPaused && !wasWitnessPaused {
            SoundManager.shared.play(.witnessPause, volume: 0.9)
            progressBgNode.run(.sequence([
                .moveBy(x: 6, y: 0, duration: 0.04),
                .moveBy(x: -12, y: 0, duration: 0.04),
                .moveBy(x: 6, y: 0, duration: 0.04)
            ]))
        }
        wasWitnessPaused = nowPaused

        let myDone = snapshot.players.first(where: { $0.id == localPlayerId })?.objectiveCompleted ?? false
        if myDone && !wasObjectiveDone && latestSnapshot != nil {
            SoundManager.shared.play(.taskComplete, volume: 0.7)
        }
        wasObjectiveDone = myDone

        let myLevCount = snapshot.leverageCards.filter { $0.holderId == localPlayerId && !$0.isTorn }.count
        if myLevCount > prevLeverageCount {
            SoundManager.shared.play(.shutterLeverage, volume: 0.85)
            cameraFlashOverlay.alpha = 0.78
            cameraFlashOverlay.run(.fadeOut(withDuration: 0.25))
        }
        prevLeverageCount = myLevCount

        let curProg = snapshot.activeTaskProgress?.progress ?? 0
        if curProg > prevTaskProgress + 0.12,
           let me = snapshot.players.first(where: { $0.id == localPlayerId }) {
            spawnTaskSparks(at: CGPoint(x: me.x, y: me.y))
            SoundManager.shared.play(.click, volume: 0.55)
        }
        prevTaskProgress = curProg

        let isNowSpooked = snapshot.players.first(where: { $0.id == localPlayerId })?.isSpooked ?? false
        if isNowSpooked && !wasSpooked && latestSnapshot != nil {
            SoundManager.shared.play(.ghostBoo, volume: 0.92)
            worldCamera.run(.sequence([
                .moveBy(x: 10, y: 6, duration: 0.04),
                .moveBy(x: -20, y: -12, duration: 0.04),
                .moveBy(x: 16, y: 10, duration: 0.04),
                .moveBy(x: -6, y: -4, duration: 0.04)
            ]))
        }
        wasSpooked = isNowSpooked

        self.latestSnapshot = snapshot
        self.localPlayerId = localPlayerId
        self.speakingPlayerIds = speakingPlayerIds
        syncDoors(snapshot.doors)
        syncDoorTugs(snapshot.doorTugs)
        syncDecals(snapshot.decals)
        syncItems(snapshot.items)
        syncActors(snapshot.players, isBlackout: snapshot.isBlackout)
        syncPaperPlanes(snapshot.paperPlanes)
        syncSoundRipples(snapshot.soundRipples, matchTime: snapshot.matchTime)
        syncSoundEdgeIndicators(snapshot: snapshot)
        syncAllyBloodline(snapshot: snapshot)
        syncSilhouettes(snapshot.silhouettes, isFlash: snapshot.isLightningFlash)
        // Universal visual atmosphere for match entropy & local player stress
        let entTargetAlpha: CGFloat
        switch snapshot.entropyPhase {
        case .calm: entTargetAlpha = 0.0
        case .tense: entTargetAlpha = 0.04
        case .volatile: entTargetAlpha = 0.10
        case .meltdown: entTargetAlpha = 0.16 + 0.04 * CGFloat(sin(snapshot.matchTime * 5.0))
        }
        entropyMoodOverlay.alpha = entTargetAlpha
        let myStress = snapshot.players.first(where: { $0.id == localPlayerId })?.stress ?? 0
        if myStress >= 55 {
            let intensity = CGFloat(min(1.0, (myStress - 55.0) / 45.0))
            stressPulseOverlay.alpha = (0.06 + 0.07 * intensity) * (0.65 + 0.35 * CGFloat(abs(sin(snapshot.matchTime * 6.5))))
        } else {
            stressPulseOverlay.alpha = 0
        }
        updateFog(snapshot: snapshot)
        syncMemoryEchoes(snapshot: snapshot)
        updateChannelArc(snapshot: snapshot)
        updateTraceRing(snapshot: snapshot)
        updatePrivateGuidanceAndPrompt(snapshot: snapshot)
        updateMiniMap(snapshot: snapshot)
    }

    public func pulseMemoryEchoes() {
        guard let snap = latestSnapshot else { return }
        echoPulseBoostUntil = snap.matchTime + 2.6
        syncMemoryEchoes(snapshot: snap)
        SoundManager.shared.play(.click, volume: 0.45)
    }

    private func buildTraceRingButtons() {
        traceRingNode.removeAllChildren()
        let ring = SKShapeNode(circleOfRadius: 34)
        ring.strokeColor = PixelArtFactory.color(hex: "#F48FB1", alpha: 0.52)
        ring.fillColor = .clear
        ring.lineWidth = 1.4
        traceRingNode.addChild(ring)

        let specs: [(name: String, icon: String, dx: CGFloat, dy: CGFloat, color: String)] = [
            ("inspect", "🔍", 0, 34, "#4FC3F7"),
            ("scrub", "🧼", -29.5, -17, "#80DEEA"),
            ("compare", "🧬", 29.5, -17, "#EA80FC")
        ]
        for s in specs {
            let btn = SKShapeNode(circleOfRadius: 14)
            btn.name = "traceBtn_\(s.name)"
            btn.position = CGPoint(x: s.dx, y: s.dy)
            btn.fillColor = PixelArtFactory.color(hex: "#161B26", alpha: 0.94)
            btn.strokeColor = PixelArtFactory.color(hex: s.color, alpha: 0.95)
            btn.lineWidth = 1.8
            let glyph = SKLabelNode(text: s.icon)
            glyph.fontSize = 13
            glyph.verticalAlignmentMode = .center
            glyph.horizontalAlignmentMode = .center
            glyph.position = CGPoint(x: 0, y: -1)
            btn.addChild(glyph)
            traceRingNode.addChild(btn)
        }
    }

    private func showTraceRing(category: String, id: String, at pos: CGPoint) {
        traceRingTarget = (category, id, pos)
        traceRingNode.position = pos
        traceRingNode.isHidden = false
        traceRingNode.setScale(0.65)
        traceRingNode.run(.scale(to: 1.0, duration: 0.14))
        SoundManager.shared.play(.click, volume: 0.55)
    }

    private func hideTraceRing() {
        traceRingTarget = nil
        traceRingNode.isHidden = true
    }

    private func updateTraceRing(snapshot: GameSnapshot) {
        guard let target = traceRingTarget else { return }
        guard snapshot.phase == .freeRoam,
              let me = snapshot.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive,
              snapshot.traceSummaryByKey["\(target.cat):\(target.id)"] != nil else {
            hideTraceRing()
            return
        }
        var currentPos = target.pos
        if target.cat == "player", let p = snapshot.players.first(where: { $0.id == target.id && $0.status == .alive && $0.x >= 0 }) {
            currentPos = CGPoint(x: p.x, y: p.y)
        } else if target.cat == "item", let it = snapshot.items.first(where: { $0.id == target.id }), case .floor(_, let ix, let iy) = it.location {
            currentPos = CGPoint(x: ix, y: iy)
        }
        if hypot(Double(currentPos.x) - me.x, Double(currentPos.y) - me.y) > 165.0 {
            hideTraceRing()
            return
        }
        traceRingTarget = (target.cat, target.id, currentPos)
        traceRingNode.position = currentPos
    }

    private func dirtyEntity(at pt: CGPoint, in snap: GameSnapshot) -> (cat: String, id: String, pos: CGPoint)? {
        let dirtyKeys = Set(snap.traceSummaryByKey.keys)
        guard !dirtyKeys.isEmpty else { return nil }
        for item in snap.items where dirtyKeys.contains("item:\(item.id)") {
            if case .floor(_, let ix, let iy) = item.location, hypot(ix - Double(pt.x), iy - Double(pt.y)) <= 28 {
                return ("item", item.id, CGPoint(x: ix, y: iy))
            }
        }
        for p in snap.players where p.status == .alive && p.x >= 0 && dirtyKeys.contains("player:\(p.id)") {
            if hypot(p.x - Double(pt.x), p.y - Double(pt.y)) <= 28 {
                return ("player", p.id, CGPoint(x: p.x, y: p.y))
            }
        }
        for d in scenario.map.doors where dirtyKeys.contains("door:\(d.id)") {
            if hypot(d.x - Double(pt.x), d.y - Double(pt.y)) <= 38 {
                return ("door", d.id, CGPoint(x: d.x, y: d.y))
            }
        }
        for c in scenario.map.containers where dirtyKeys.contains("container:\(c.id)") {
            if hypot(c.x - Double(pt.x), c.y - Double(pt.y)) <= 36 {
                return ("container", c.id, CGPoint(x: c.x, y: c.y))
            }
        }
        for f in scenario.map.fixtures where dirtyKeys.contains("fixture:\(f.id)") {
            if hypot(f.x - Double(pt.x), f.y - Double(pt.y)) <= 40 {
                return ("fixture", f.id, CGPoint(x: f.x, y: f.y))
            }
        }
        return nil
    }

    private func handleTraceRingClick(at pt: CGPoint) -> Bool {
        guard let target = traceRingTarget, !traceRingNode.isHidden else { return false }
        let local = CGPoint(x: pt.x - traceRingNode.position.x, y: pt.y - traceRingNode.position.y)
        let checks: [(name: String, pos: CGPoint)] = [
            ("inspect", CGPoint(x: 0, y: 34)),
            ("scrub", CGPoint(x: -29.5, y: -17)),
            ("compare", CGPoint(x: 29.5, y: -17))
        ]
        for c in checks where hypot(local.x - c.pos.x, local.y - c.pos.y) <= 18 {
            switch c.name {
            case "inspect":
                spawnTaskSparks(at: target.pos, hex: "#4FC3F7")
                SoundManager.shared.play(.click, volume: 0.7)
                onInspectTraces?(target.cat, target.id)
            case "scrub":
                spawnTaskSparks(at: target.pos, hex: "#80DEEA")
                SoundManager.shared.play(.click, volume: 0.7)
                onScrubTraces?(target.cat, target.id)
            case "compare":
                triggerCompareLineage(explicitTarget: (target.cat, target.id, target.pos))
            default:
                break
            }
            hideTraceRing()
            return true
        }
        return false
    }

    private func syncMemoryEchoes(snapshot: GameSnapshot) {
        memoryEchoLayer.removeAllChildren()
        guard snapshot.phase == .freeRoam, !snapshot.observedFacts.isEmpty else { return }
        let tileSize = scenario.map.tileSize
        let isBoosted = snapshot.matchTime < echoPulseBoostUntil
        for (idx, obs) in snapshot.observedFacts.suffix(8).enumerated() {
            guard let room = scenario.map.rooms.first(where: { $0.name == obs.roomLabel }) else { continue }
            let rect = room.worldRect(tileSize: tileSize)
            let cx = (rect.minX + rect.maxX) * 0.5
            let cy = (rect.minY + rect.maxY) * 0.5
            let spanX = max(12.0, (rect.maxX - rect.minX) * 0.28)
            let spanY = max(12.0, (rect.maxY - rect.minY) * 0.28)
            let stableSeed = obs.id.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
            let ox = Double((abs(stableSeed) % 11) - 5) / 5.0 * spanX
            let oy = Double((abs(stableSeed / 11) % 11) - 5) / 5.0 * spanY
            let pos = CGPoint(x: cx + ox, y: cy + oy)

            let baseAlpha = max(0.24, min(0.86, obs.confidence * (obs.isBlurred ? 0.62 : 0.92)))
            let pulse = 0.85 + 0.15 * sin(snapshot.matchTime * 3.0 + Double(idx))
            let alpha = CGFloat(min(1.0, baseAlpha * pulse * (isBoosted ? 1.45 : 1.0)))
            let colorHex = obs.isBlurred ? "#9FA8DA" : (obs.confidence >= 0.7 ? "#80CBC4" : "#FFE082")
            let radius: CGFloat = (obs.isBlurred ? 24.0 : 18.0) + CGFloat(isBoosted ? 8.0 : 0.0)

            let baseCircle = CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2), transform: nil)
            let ringPath: CGPath = obs.isBlurred ? baseCircle.copy(dashingWithPhase: CGFloat(snapshot.matchTime * 10), lengths: [5, 5]) : baseCircle
            let ring = SKShapeNode(path: ringPath)
            ring.strokeColor = PixelArtFactory.color(hex: colorHex, alpha: alpha)
            ring.fillColor = PixelArtFactory.color(hex: colorHex, alpha: alpha * 0.16)
            ring.lineWidth = isBoosted ? 2.4 : 1.5
            ring.position = pos
            memoryEchoLayer.addChild(ring)

            let icon = SKLabelNode(text: obs.isBlurred ? "🌫" : "👁")
            icon.fontSize = isBoosted ? 14 : 11
            icon.alpha = alpha
            icon.verticalAlignmentMode = .center
            icon.horizontalAlignmentMode = .center
            icon.position = pos
            memoryEchoLayer.addChild(icon)
        }
    }

    public func convertSwiftUILocationToWorld(_ point: CGPoint, viewSize: CGSize) -> Point2D {
        let dx = Double(point.x - viewSize.width * 0.5) * Double(worldCamera.xScale)
        let dy = Double((viewSize.height * 0.5) - point.y) * Double(worldCamera.yScale)
        return Point2D(x: Double(worldCamera.position.x) + dx, y: Double(worldCamera.position.y) + dy)
    }

    private func buildViewfinderNode() {
        viewfinderNode.removeAllChildren()
        viewfinderNode.zPosition = 85
        let half: CGFloat = 46
        let arm: CGFloat = 14
        let path = CGMutablePath()
        // 4 crisp retro pixel L-brackets
        path.move(to: CGPoint(x: -half, y: half - arm)); path.addLine(to: CGPoint(x: -half, y: half)); path.addLine(to: CGPoint(x: -half + arm, y: half))
        path.move(to: CGPoint(x: half - arm, y: half)); path.addLine(to: CGPoint(x: half, y: half)); path.addLine(to: CGPoint(x: half, y: half - arm))
        path.move(to: CGPoint(x: -half, y: -half + arm)); path.addLine(to: CGPoint(x: -half, y: -half)); path.addLine(to: CGPoint(x: -half + arm, y: -half))
        path.move(to: CGPoint(x: half - arm, y: -half)); path.addLine(to: CGPoint(x: half, y: -half)); path.addLine(to: CGPoint(x: half, y: -half + arm))
        let brackets = SKShapeNode(path: path)
        brackets.strokeColor = PixelArtFactory.color(hex: "#FFD54F")
        brackets.lineWidth = 2.5
        viewfinderNode.addChild(brackets)

        let cross = SKShapeNode(circleOfRadius: 4)
        cross.strokeColor = PixelArtFactory.color(hex: "#FF5252")
        cross.fillColor = .clear
        cross.lineWidth = 1.5
        viewfinderNode.addChild(cross)

        let rec = SKLabelNode(text: "REC ● 点击抓拍")
        rec.fontName = "Menlo-Bold"
        rec.fontSize = 9
        rec.fontColor = PixelArtFactory.color(hex: "#FF8A80")
        rec.position = CGPoint(x: 0, y: half + 6)
        viewfinderNode.addChild(rec)
        viewfinderNode.isHidden = true
        addChild(viewfinderNode)
    }

    private func syncSoundRipples(_ ripples: [SoundRipple], matchTime: Double) {
        let activeIDs = Set(ripples.map(\.id))
        for (id, node) in rippleNodes where !activeIDs.contains(id) {
            node.removeFromParent()
            rippleNodes.removeValue(forKey: id)
        }
        for r in ripples {
            let duration = max(0.2, r.expiresAt - r.createdAt)
            let progress = max(0.0, min(1.0, (matchTime - r.createdAt) / duration))
            let node: SKNode
            if let existing = rippleNodes[r.id] {
                node = existing
            } else {
                node = SKNode()
                node.position = CGPoint(x: r.x, y: r.y)
                let ring = SKShapeNode(circleOfRadius: CGFloat(r.radius))
                ring.name = "ring"
                ring.strokeColor = PixelArtFactory.color(hex: r.colorHex, alpha: 0.9)
                ring.fillColor = .clear
                ring.lineWidth = 2.4
                node.addChild(ring)

                let lbl = SKLabelNode(text: r.label)
                lbl.fontName = "Menlo-Bold"
                lbl.fontSize = 11
                lbl.fontColor = PixelArtFactory.color(hex: r.colorHex)
                lbl.position = CGPoint(x: 0, y: 12)
                node.addChild(lbl)
                rippleLayer.addChild(node)
                rippleNodes[r.id] = node
            }
            if let ring = node.childNode(withName: "ring") as? SKShapeNode {
                ring.setScale(CGFloat(0.18 + progress * 0.82))
                ring.alpha = CGFloat(max(0.0, 1.0 - progress))
            }
            node.alpha = CGFloat(max(0.0, 1.0 - progress * 0.88))
        }
    }

    private func syncSoundEdgeIndicators(snapshot: GameSnapshot) {
        guard snapshot.phase == .freeRoam,
              let me = snapshot.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive else {
            for (_, arc) in soundEdgeArcs { arc.removeFromParent() }
            soundEdgeArcs.removeAll()
            return
        }
        let ripples = snapshot.soundRipples
        let activeIDs = Set(ripples.map(\.id))
        for (id, arc) in soundEdgeArcs where !activeIDs.contains(id) {
            arc.removeFromParent()
            soundEdgeArcs.removeValue(forKey: id)
        }
        let camHalfW = max(120.0, Double(size.width * worldCamera.xScale) * 0.5)
        let camHalfH = max(90.0, Double(size.height * worldCamera.yScale) * 0.5)
        let ringRadius = min(camHalfW, camHalfH) * 0.62

        for r in ripples {
            let dx = r.x - me.x
            let dy = r.y - me.y
            let dist = hypot(dx, dy)
            // Skip noises right on top of the local player
            guard dist > 48.0 else {
                soundEdgeArcs[r.id]?.isHidden = true
                continue
            }
            let angle = atan2(dy, dx)
            var delta = angle - me.facingAngle
            while delta > Double.pi { delta -= Double.pi * 2.0 }
            while delta < -Double.pi { delta += Double.pi * 2.0 }
            let outsideCone = abs(delta) > VisibilitySystem.defaultHalfConeRadians
            let offScreen = abs(r.x - Double(worldCamera.position.x)) > (camHalfW * 0.88)
                || abs(r.y - Double(worldCamera.position.y)) > (camHalfH * 0.88)
            guard outsideCone || offScreen else {
                soundEdgeArcs[r.id]?.isHidden = true
                continue
            }
            let arc: SKShapeNode
            if let existing = soundEdgeArcs[r.id] {
                arc = existing
            } else {
                arc = SKShapeNode()
                let p = CGMutablePath()
                p.addArc(center: .zero, radius: CGFloat(ringRadius), startAngle: -0.22, endAngle: 0.22, clockwise: false)
                arc.path = p
                arc.lineWidth = 3.2
                arc.lineCap = .round
                arc.fillColor = .clear
                soundEdgeLayer.addChild(arc)
                soundEdgeArcs[r.id] = arc
            }
            arc.isHidden = false
            arc.strokeColor = PixelArtFactory.color(hex: r.colorHex, alpha: 0.88)
            arc.zRotation = CGFloat(angle)
            let duration = max(0.2, r.expiresAt - r.createdAt)
            let progress = max(0.0, min(1.0, (snapshot.matchTime - r.createdAt) / duration))
            let distFade = max(0.32, min(1.0, 1.0 - dist / 900.0))
            arc.alpha = CGFloat((1.0 - progress) * distFade)
            arc.setScale(CGFloat(0.95 + progress * 0.08))
        }
    }

    private func syncAllyBloodline(snapshot: GameSnapshot) {
        guard snapshot.phase == .freeRoam,
              let me = snapshot.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive else {
            allyLineNode.isHidden = true
            return
        }
        let activeAllyIds = Set(snapshot.secretPacts.filter { $0.status == "active" }.compactMap { pact -> String? in
            if pact.proposerId == me.id { return pact.targetId }
            if pact.targetId == me.id { return pact.proposerId }
            return nil
        })
        guard let ally = snapshot.players.first(where: { activeAllyIds.contains($0.id) && $0.status == .alive && $0.x >= 0 }) else {
            allyLineNode.isHidden = true
            return
        }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: me.x, y: me.y))
        path.addLine(to: CGPoint(x: ally.x, y: ally.y))
        allyLineNode.path = path.copy(dashingWithPhase: CGFloat(snapshot.matchTime * 22), lengths: [6, 6])
        allyLineNode.isHidden = false
    }

    private func updateMiniMap(snapshot: GameSnapshot) {
        let show = (snapshot.phase == .freeRoam)
        miniMapNode.isHidden = !show
        guard show else { return }
        if let me = snapshot.players.first(where: { $0.id == localPlayerId }), me.x >= 0 {
            miniMapSelfDot.position = CGPoint(x: CGFloat(me.x) * miniMapScale, y: CGFloat(me.y) * miniMapScale)
            miniMapSelfDot.isHidden = false
        } else {
            miniMapSelfDot.isHidden = true
        }
        if let g = snapshot.taskGuidance {
            miniMapTaskDot.position = CGPoint(x: CGFloat(g.targetX) * miniMapScale, y: CGFloat(g.targetY) * miniMapScale)
            miniMapTaskDot.isHidden = false
        } else {
            miniMapTaskDot.isHidden = true
        }
    }

    private func buildPrivateGuidanceNodes() {
        guidanceLayer.zPosition = 75

        // Pulsing gold beacon over target location (rendered ABOVE fog so player knows where to go!)
        targetBeaconNode.strokeColor = PixelArtFactory.color(hex: "#FFD54F")
        targetBeaconNode.fillColor = PixelArtFactory.color(hex: "#FFD54F", alpha: 0.16)
        targetBeaconNode.lineWidth = 2.5
        targetBeaconNode.isHidden = true
        let pulse = SKAction.repeatForever(.sequence([
            .scale(to: 1.25, duration: 0.6),
            .scale(to: 0.92, duration: 0.6)
        ]))
        targetBeaconNode.run(pulse)
        guidanceLayer.addChild(targetBeaconNode)

        targetBadgeLabel.fontName = "Menlo-Bold"
        targetBadgeLabel.fontSize = 10
        targetBadgeLabel.fontColor = PixelArtFactory.color(hex: "#FFE082")
        targetBadgeLabel.isHidden = true
        guidanceLayer.addChild(targetBadgeLabel)

        // Orbiting golden directional arrow around the player pointing to task target
        let arrowPath = CGMutablePath()
        arrowPath.move(to: CGPoint(x: 12, y: 0))
        arrowPath.addLine(to: CGPoint(x: -6, y: 7))
        arrowPath.addLine(to: CGPoint(x: -2, y: 0))
        arrowPath.addLine(to: CGPoint(x: -6, y: -7))
        arrowPath.closeSubpath()
        guideArrowNode.path = arrowPath
        guideArrowNode.fillColor = PixelArtFactory.color(hex: "#FFD54F")
        guideArrowNode.strokeColor = PixelArtFactory.color(hex: "#1B1306")
        guideArrowNode.lineWidth = 1.5
        guideArrowContainer.addChild(guideArrowNode)
        guideArrowContainer.isHidden = true
        guidanceLayer.addChild(guideArrowContainer)

        guideDistanceLabel.fontName = "Menlo-Bold"
        guideDistanceLabel.fontSize = 9
        guideDistanceLabel.fontColor = PixelArtFactory.color(hex: "#FFE082")
        guideDistanceLabel.isHidden = true
        guidanceLayer.addChild(guideDistanceLabel)

        // In-world floating keycap prompt above player (no mouse clicking needed!)
        promptBgNode.fillColor = NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.09, alpha: 0.9)
        promptBgNode.strokeColor = PixelArtFactory.color(hex: "#FFD54F")
        promptBgNode.lineWidth = 1.5
        promptBgNode.isHidden = true
        guidanceLayer.addChild(promptBgNode)

        promptLabel.fontName = "Menlo-Bold"
        promptLabel.fontSize = 10
        promptLabel.fontColor = .white
        promptLabel.verticalAlignmentMode = .center
        promptBgNode.addChild(promptLabel)

        // Stealth Task Progress Bar (visible strictly to local player!)
        progressBgNode.path = CGPath(roundedRect: CGRect(x: -54, y: -8, width: 108, height: 14), cornerWidth: 3, cornerHeight: 3, transform: nil)
        progressBgNode.fillColor = NSColor(calibratedRed: 0.04, green: 0.04, blue: 0.06, alpha: 0.92)
        progressBgNode.strokeColor = PixelArtFactory.color(hex: "#FFD54F")
        progressBgNode.lineWidth = 1.5
        progressBgNode.isHidden = true
        guidanceLayer.addChild(progressBgNode)

        progressFillNode.anchorPoint = CGPoint(x: 0, y: 0.5)
        progressFillNode.position = CGPoint(x: -50, y: -1)
        progressFillNode.size = CGSize(width: 100, height: 8)
        progressFillNode.color = PixelArtFactory.color(hex: "#FFD54F")
        progressBgNode.addChild(progressFillNode)

        progressStatusLabel.fontName = "Menlo-Bold"
        progressStatusLabel.fontSize = 9
        progressStatusLabel.fontColor = PixelArtFactory.color(hex: "#FFE082")
        progressStatusLabel.position = CGPoint(x: 0, y: 12)
        progressBgNode.addChild(progressStatusLabel)
    }

    private func updatePrivateGuidanceAndPrompt(snapshot: GameSnapshot) {
        guard snapshot.phase == .freeRoam,
              let me = snapshot.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive else {
            targetBeaconNode.isHidden = true
            targetBadgeLabel.isHidden = true
            guideArrowContainer.isHidden = true
            guideDistanceLabel.isHidden = true
            promptBgNode.isHidden = true
            progressBgNode.isHidden = true
            return
        }

        // 1. Task Guidance Beacon + Orbiting Arrow
        if let g = snapshot.taskGuidance {
            let target = CGPoint(x: g.targetX, y: g.targetY)
            targetBeaconNode.position = target
            targetBeaconNode.isHidden = false
            targetBadgeLabel.text = "🎯 \(g.targetLabel)"
            targetBadgeLabel.position = CGPoint(x: target.x, y: target.y + 28)
            targetBadgeLabel.isHidden = false

            let dx = g.targetX - me.x
            let dy = g.targetY - me.y
            let dist = hypot(dx, dy)
            if dist > 64 {
                let angle = atan2(dy, dx)
                let orbitR: Double = 46.0
                guideArrowContainer.position = CGPoint(x: me.x + cos(angle) * orbitR, y: me.y + sin(angle) * orbitR)
                guideArrowContainer.zRotation = CGFloat(angle)
                guideArrowContainer.isHidden = false
                let meters = max(1, Int(dist / 24.0))
                guideDistanceLabel.text = "\(g.targetRoomName) \(meters)m"
                guideDistanceLabel.position = CGPoint(x: me.x, y: me.y - 36)
                guideDistanceLabel.isHidden = false
            } else {
                guideArrowContainer.isHidden = true
                guideDistanceLabel.isHidden = true
            }
        } else {
            targetBeaconNode.isHidden = true
            targetBadgeLabel.isHidden = true
            guideArrowContainer.isHidden = true
            guideDistanceLabel.isHidden = true
        }

        // 2. Stealth Progress Bar (pauses & flashes crimson when a witness walks in!)
        if let prog = snapshot.activeTaskProgress, (prog.isActivelyChanneling || prog.progress > 0.01) {
            progressBgNode.isHidden = false
            progressBgNode.position = CGPoint(x: me.x, y: me.y + 54)
            let clamped = CGFloat(max(0.0, min(1.0, prog.progress)))
            progressFillNode.size = CGSize(width: max(2, 100 * clamped), height: 8)
            let pct = Int(clamped * 100)
            if prog.isPausedByWitness {
                progressBgNode.strokeColor = PixelArtFactory.color(hex: "#FF3B30")
                progressFillNode.color = PixelArtFactory.color(hex: "#FF3B30")
                progressStatusLabel.text = "⚠️ 有人来了！任务暂停 \(pct)%"
                progressStatusLabel.fontColor = PixelArtFactory.color(hex: "#FF8A80")
            } else if prog.isActivelyChanneling {
                progressBgNode.strokeColor = PixelArtFactory.color(hex: "#FFD54F")
                progressFillNode.color = PixelArtFactory.color(hex: "#FFD54F")
                progressStatusLabel.text = "正在悄悄执行任务… \(pct)%"
                progressStatusLabel.fontColor = PixelArtFactory.color(hex: "#FFE082")
            } else {
                progressBgNode.strokeColor = PixelArtFactory.color(hex: "#90A4AE")
                progressFillNode.color = PixelArtFactory.color(hex: "#90A4AE")
                progressStatusLabel.text = "已保存进度 \(pct)% · 返回按[F]继续"
                progressStatusLabel.fontColor = PixelArtFactory.color(hex: "#CFD8DC")
            }
        } else {
            progressBgNode.isHidden = true
        }

        // 3. Nearest Context Key Prompt (pure keyboard interaction!)
        var promptText: String? = nil
        if let g = snapshot.taskGuidance, hypot(g.targetX - me.x, g.targetY - me.y) <= 104 {
            if let prog = snapshot.activeTaskProgress, prog.isPausedByWitness {
                promptText = "⏸ 等旁边人离开后自动继续"
            } else if let prog = snapshot.activeTaskProgress, prog.isActivelyChanneling {
                promptText = "连按 [F] 加速！(\(Int(prog.progress * 100))%) · [Esc] 假装路过"
            } else if let prog = snapshot.activeTaskProgress, prog.progress > 0.01 {
                promptText = "[F] 继续任务 (\(Int(prog.progress * 100))%)"
            } else {
                promptText = g.actionHint
            }
        } else if let nearTarget = snapshot.players.first(where: { $0.id != me.id && $0.status == .alive && $0.x >= 0 && hypot($0.x - me.x, $0.y - me.y) <= 105 }) {
            let hasPhoto = snapshot.leverageCards.contains { $0.holderId == me.id && $0.targetPlayerId == nearTarget.id && !$0.isTorn }
            if hasPhoto {
                promptText = "📸 [1]勒索  [2]撕照放过  [3]血契  [K]灭口"
            } else {
                promptText = "[C]抓拍  [G]偷塞  [3]血契  [K]灭口"
            }
        } else if let item = snapshot.items.first(where: {
            if case .floor(_, let ix, let iy) = $0.location { return hypot(ix - me.x, iy - me.y) <= 84 }
            return false
        }) {
            promptText = "[F] 捡起「\(item.name)」"
        } else if snapshot.decals.contains(where: { hypot($0.x - me.x, $0.y - me.y) <= 84 }) {
            promptText = "[F] 擦除地上污渍"
        } else if let c = scenario.map.containers.first(where: { $0.canHidePlayer && hypot($0.x - me.x, $0.y - me.y) <= 84 }) {
            promptText = me.isHidden ? "[Space] 钻出\(c.name)" : "[Space] 躲进\(c.name)"
        } else if let d = scenario.map.doors.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 84 }) {
            let locked = snapshot.doors.first(where: { $0.id == d.id })?.isLocked ?? false
            promptText = locked ? "[L] 解锁\(d.name)" : "[L] 反锁\(d.name)"
        } else if let sr = scenario.map.fixtures.first(where: { $0.hasCapability(.disguiseStation) && hypot($0.x - me.x, $0.y - me.y) <= 88 }) {
            promptText = "[V] 套假鞋套（\(sr.name)·5步假脚印）"
        }

        if let text = promptText {
            promptLabel.text = text
            let width = max(120, CGFloat(text.count) * 11 + 22)
            promptBgNode.path = CGPath(roundedRect: CGRect(x: -width * 0.5, y: -11, width: width, height: 22), cornerWidth: 4, cornerHeight: 4, transform: nil)
            promptBgNode.position = CGPoint(x: me.x, y: me.y + 38)
            promptBgNode.isHidden = false
        } else {
            promptBgNode.isHidden = true
        }
    }

    private func buildStaticManor() {
        let ts = scenario.map.tileSize

        // Rooms
        for room in scenario.map.rooms {
            let r = room.worldRect(tileSize: ts)
            let w = r.maxX - r.minX
            let h = r.maxY - r.minY
            let floorHex: String
            switch room.floorStyle {
            case "carpet_red": floorHex = "#4E2428"
            case "wood_dark": floorHex = "#3A2C22"
            case "wood_warm": floorHex = "#4B3829"
            case "runner_green": floorHex = "#2A3E36"
            case "tile_stone": floorHex = "#3D4249"
            case "stone_cold": floorHex = "#2A2F38"
            default: floorHex = "#35353B"
            }

            let floorNode = SKSpriteNode(color: PixelArtFactory.color(hex: floorHex), size: CGSize(width: w, height: h))
            floorNode.position = CGPoint(x: r.minX + w * 0.5, y: r.minY + h * 0.5)
            floorNode.zPosition = 0
            mapLayer.addChild(floorNode)

            // Subtle pixel floor tile grid lines
            let gridPath = CGMutablePath()
            for gx in stride(from: r.minX, through: r.maxX, by: ts) {
                gridPath.move(to: CGPoint(x: gx, y: r.minY))
                gridPath.addLine(to: CGPoint(x: gx, y: r.maxY))
            }
            for gy in stride(from: r.minY, through: r.maxY, by: ts) {
                gridPath.move(to: CGPoint(x: r.minX, y: gy))
                gridPath.addLine(to: CGPoint(x: r.maxX, y: gy))
            }
            let grid = SKShapeNode(path: gridPath)
            grid.strokeColor = NSColor(white: 0.0, alpha: 0.16)
            grid.lineWidth = 1
            grid.zPosition = 1
            mapLayer.addChild(grid)

            // Room name label
            let label = SKLabelNode(text: room.name)
            label.fontName = "Menlo-Bold"
            label.fontSize = 11
            label.fontColor = NSColor(white: 0.92, alpha: 0.55)
            label.position = CGPoint(x: r.minX + w * 0.5, y: r.maxY - 18)
            label.zPosition = 4
            mapLayer.addChild(label)
            roomLabels.append(label)
        }

        // Walls (drawn from exact VisibilitySystem segments!)
        for seg in walls {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: seg.a.x, y: seg.a.y))
            p.addLine(to: CGPoint(x: seg.b.x, y: seg.b.y))
            let wallNode = SKShapeNode(path: p)
            wallNode.strokeColor = PixelArtFactory.color(hex: "#191512")
            wallNode.lineWidth = 7
            wallNode.lineCap = .square
            wallNode.zPosition = 6
            mapLayer.addChild(wallNode)

            let topRim = SKShapeNode(path: p)
            topRim.strokeColor = PixelArtFactory.color(hex: "#46392E")
            topRim.lineWidth = 3
            topRim.lineCap = .square
            topRim.zPosition = 7
            mapLayer.addChild(topRim)
        }

        // Doors
        for d in scenario.map.doors {
            let sprite = SKSpriteNode(
                color: PixelArtFactory.color(hex: "#6B543E", alpha: 0.45),
                size: CGSize(width: d.width, height: max(8, d.isHorizontal ? 10 : d.height))
            )
            sprite.position = CGPoint(x: d.x, y: d.y)
            sprite.zPosition = 8
            mapLayer.addChild(sprite)
            doorNodes[d.id] = sprite
        }

        // Containers (Safe, Desk, Wardrobes, Bag)
        for c in scenario.map.containers {
            let colHex: String
            switch c.kind {
            case "safe": colHex = "#37474F"
            case "wardrobe": colHex = "#5D4037"
            case "trunk": colHex = "#6D4C41"
            default: colHex = "#795548"
            }
            let box = SKSpriteNode(color: PixelArtFactory.color(hex: colHex), size: CGSize(width: 28, height: 24))
            box.position = CGPoint(x: c.x, y: c.y)
            box.zPosition = 10
            mapLayer.addChild(box)

            let border = SKShapeNode(rectOf: CGSize(width: 28, height: 24))
            border.strokeColor = c.canHidePlayer ? PixelArtFactory.color(hex: "#D7B96B") : PixelArtFactory.color(hex: "#261B16")
            border.lineWidth = 2
            border.zPosition = 11
            box.addChild(border)

            let tag = SKLabelNode(text: c.canHidePlayer ? "🗄" : "📦")
            tag.fontSize = 11
            tag.verticalAlignmentMode = .center
            tag.zPosition = 12
            box.addChild(tag)
        }

        // Fixtures (Fireplace, Clock, Bell, Fusebox, ShoeRack, Vent, Gramophone)
        for f in scenario.map.fixtures {
            let emoji: String
            let tint: String
            if f.hasCapability(.destroyStation) { emoji = "🔥"; tint = "#BF360C" }
            else if f.hasCapability(.clockTamper) { emoji = "🕰"; tint = "#8D6E63" }
            else if f.hasCapability(.meetingBell) { emoji = "🔔"; tint = "#FBC02D" }
            else if f.hasCapability(.powerSwitch) { emoji = "⚡️"; tint = "#455A64" }
            else if f.hasCapability(.disguiseStation) { emoji = "👢"; tint = "#6D4C41" }
            else if f.hasCapability(.ventPass) { emoji = "🕳"; tint = "#263238" }
            else if f.hasCapability(.dropOff) { emoji = "📜"; tint = "#A1887F" }
            else { emoji = "📻"; tint = "#546E7A" }
            let base = SKSpriteNode(color: PixelArtFactory.color(hex: tint), size: CGSize(width: 26, height: 22))
            base.position = CGPoint(x: f.x, y: f.y)
            base.zPosition = 10
            mapLayer.addChild(base)

            let icon = SKLabelNode(text: emoji)
            icon.fontSize = 13
            icon.verticalAlignmentMode = .center
            icon.zPosition = 12
            base.addChild(icon)

            if f.hasCapability(.meetingBell) {
                // Big Oak Roundtable visual under the bell
                let table = SKShapeNode(ellipseOf: CGSize(width: 112, height: 64))
                table.fillColor = PixelArtFactory.color(hex: "#3E2723")
                table.strokeColor = PixelArtFactory.color(hex: "#D7B96B")
                table.lineWidth = 2
                table.position = CGPoint(x: f.x, y: f.y)
                table.zPosition = 3
                mapLayer.addChild(table)
            }
        }

        // Victim Corpse on Study Persian Rug
        let v = scenario.meta.victim
        let corpse = SKSpriteNode(texture: PixelArtFactory.makeCorpseTexture())
        corpse.size = CGSize(width: 48, height: 24)
        corpse.position = CGPoint(x: v.x, y: v.y)
        corpse.zPosition = 14
        mapLayer.addChild(corpse)

        let skull = SKLabelNode(text: "维克多(死者)")
        skull.fontName = "Menlo-Bold"
        skull.fontSize = 9
        skull.fontColor = PixelArtFactory.color(hex: "#FF8A80")
        skull.position = CGPoint(x: v.x, y: v.y + 18)
        skull.zPosition = 15
        mapLayer.addChild(skull)
    }

    private func syncDoors(_ states: [DoorState]) {
        let traceKeys = latestSnapshot?.traceSummaryByKey ?? [:]
        let matchedKeys = Set(latestSnapshot?.matchedLineageKeys ?? [])
        for ds in states {
            guard let node = doorNodes[ds.id] else { continue }
            let isDirty = traceKeys["door:\(ds.id)"] != nil
            let isMatched = matchedKeys.contains("door:\(ds.id)")
            if ds.isLocked {
                node.color = PixelArtFactory.color(hex: "#C62828", alpha: 0.92)
            } else if isDirty {
                node.color = PixelArtFactory.color(hex: "#AD1457", alpha: 0.65)
            } else {
                node.color = PixelArtFactory.color(hex: "#6B543E", alpha: 0.25)
            }
            let existingMatch = node.childNode(withName: "lineageMatchRing")
            if isMatched {
                let ring: SKNode
                if let existing = existingMatch {
                    ring = existing
                } else {
                    let created = SKShapeNode(rectOf: CGSize(width: node.size.width + 10, height: node.size.height + 10), cornerRadius: 5)
                    created.name = "lineageMatchRing"
                    created.strokeColor = PixelArtFactory.color(hex: "#18FFFF", alpha: 0.95)
                    created.fillColor = .clear
                    created.lineWidth = 2.2
                    created.zPosition = 2
                    created.run(.repeatForever(.sequence([
                        .fadeAlpha(to: 0.35, duration: 0.45),
                        .fadeAlpha(to: 1.0, duration: 0.45)
                    ])))
                    node.addChild(created)
                    ring = created
                }
                ring.isHidden = false
            } else {
                existingMatch?.isHidden = true
            }
        }
    }

    private func syncDoorTugs(_ tugs: [DoorTugState]) {
        let activeIDs = Set(tugs.map(\.doorId))
        for (id, bar) in doorTugBars where !activeIDs.contains(id) {
            bar.removeFromParent()
            doorTugBars.removeValue(forKey: id)
        }
        for tug in tugs {
            guard let doorNode = doorNodes[tug.doorId] else { continue }
            let bar: SKNode
            if let existing = doorTugBars[tug.doorId] {
                bar = existing
            } else {
                bar = SKNode()
                bar.zPosition = 68
                let bg = SKSpriteNode(color: NSColor(calibratedWhite: 0.08, alpha: 0.92), size: CGSize(width: 44, height: 8))
                bar.addChild(bg)
                let fill = SKSpriteNode(color: PixelArtFactory.color(hex: "#FF5C8D"), size: CGSize(width: 40, height: 4))
                fill.name = "fill"
                fill.anchorPoint = CGPoint(x: 0, y: 0.5)
                fill.position = CGPoint(x: -20, y: 0)
                bar.addChild(fill)
                let icon = SKLabelNode(text: "👻死拉!")
                icon.fontName = "Menlo-Bold"
                icon.fontSize = 8
                icon.fontColor = PixelArtFactory.color(hex: "#FF80AB")
                icon.position = CGPoint(x: 0, y: 8)
                bar.addChild(icon)
                paperPlaneLayer.addChild(bar)
                doorTugBars[tug.doorId] = bar
            }
            let jitter = CGFloat(sin(CACurrentMediaTime() * 48) * 3.0)
            bar.position = CGPoint(x: doorNode.position.x + jitter, y: doorNode.position.y + 18)
            if let fill = bar.childNode(withName: "fill") as? SKSpriteNode {
                fill.size = CGSize(width: max(2, 40 * CGFloat(max(0, min(1, tug.gripStrength)))), height: 4)
            }
        }
    }

    private func syncPaperPlanes(_ planes: [PaperPlaneEntity]) {
        let activeIDs = Set(planes.map(\.id))
        for (id, node) in planeNodes where !activeIDs.contains(id) {
            node.removeFromParent()
            planeNodes.removeValue(forKey: id)
        }
        for plane in planes {
            let node: SKNode
            if let existing = planeNodes[plane.id] {
                node = existing
            } else {
                node = SKNode()
                let path = CGMutablePath()
                path.move(to: CGPoint(x: 11, y: 0))
                path.addLine(to: CGPoint(x: -8, y: 6))
                path.addLine(to: CGPoint(x: -4, y: 0))
                path.addLine(to: CGPoint(x: -8, y: -6))
                path.closeSubpath()
                let wing = SKShapeNode(path: path)
                wing.fillColor = PixelArtFactory.color(hex: "#FFF8E1")
                wing.strokeColor = PixelArtFactory.color(hex: "#FF80AB")
                wing.lineWidth = 1.6
                node.addChild(wing)
                node.zPosition = 67
                paperPlaneLayer.addChild(node)
                planeNodes[plane.id] = node
            }
            node.position = CGPoint(x: plane.x, y: plane.y)
            node.zRotation = CGFloat(atan2(plane.vy, plane.vx))
        }
    }

    private func syncDecals(_ decals: [DecalRecord]) {
        let currentIDs = Set(decals.map(\.id))
        // Remove wiped decals & update opacity in real time for scrubbing!
        decalLayer.children.forEach { child in
            if let name = child.name, let id = Int(name) {
                if let match = decals.first(where: { $0.id == id }) {
                    child.alpha = CGFloat(max(0.08, min(1.0, match.opacity)))
                } else if !currentIDs.contains(id) {
                    child.removeFromParent()
                    renderedDecalIDs.remove(id)
                }
            }
        }
        for d in decals where !renderedDecalIDs.contains(d.id) {
            renderedDecalIDs.insert(d.id)
            let freshness = SensorySystem.decalFreshness(opacity: d.opacity)
            let node: SKNode
            switch d.kind {
            case "bloodPool", "fakeBlood":
                let n = SKShapeNode(ellipseOf: CGSize(width: 22, height: 14))
                n.fillColor = PixelArtFactory.color(hex: freshness == .dry ? "#7A6A6A" : d.colorHex, alpha: CGFloat(d.opacity))
                n.strokeColor = freshness == .wet ? PixelArtFactory.color(hex: "#FFFFFF", alpha: 0.35) : .clear
                n.lineWidth = freshness == .wet ? 1.0 : 0.0
                if freshness == .wet {
                    let gloss = SKShapeNode(ellipseOf: CGSize(width: 6, height: 3))
                    gloss.fillColor = PixelArtFactory.color(hex: "#FFE0E6", alpha: 0.55)
                    gloss.strokeColor = .clear
                    gloss.position = CGPoint(x: -4, y: 3)
                    n.addChild(gloss)
                }
                node = n
            case "powder":
                let n = SKShapeNode(circleOfRadius: 8)
                n.fillColor = PixelArtFactory.color(hex: d.colorHex, alpha: 0.72)
                n.strokeColor = .clear
                node = n
            default:
                // Footprint shape depends on shoeType; freshness shifts wet->drying->dry!
                let sz: CGSize
                switch d.shoeType {
                case .boot: sz = CGSize(width: 6, height: 8)
                case .heel: sz = CGSize(width: 3, height: 4)
                case .slipper: sz = CGSize(width: 5, height: 6)
                case .none: sz = CGSize(width: 5, height: 5)
                }
                let printHex = (freshness == .dry) ? "#B0A8A2" : d.colorHex
                let n = SKSpriteNode(color: PixelArtFactory.color(hex: printHex, alpha: CGFloat(d.opacity)), size: sz)
                if freshness == .wet && !d.isFakeFootprint {
                    let wetDot = SKShapeNode(circleOfRadius: 1.3)
                    wetDot.fillColor = PixelArtFactory.color(hex: "#FFFFFF", alpha: 0.45)
                    wetDot.strokeColor = .clear
                    wetDot.position = CGPoint(x: -1, y: 1)
                    n.addChild(wetDot)
                }
                if d.isFakeFootprint {
                    let ring = SKShapeNode(rectOf: CGSize(width: sz.width + 3, height: sz.height + 3), cornerRadius: 1.5)
                    ring.strokeColor = PixelArtFactory.color(hex: "#FF5C8D", alpha: 0.8)
                    ring.fillColor = .clear
                    ring.lineWidth = 1.0
                    n.addChild(ring)
                }
                n.zRotation = CGFloat(d.angle)
                node = n
            }
            node.position = CGPoint(x: d.x, y: d.y)
            node.zPosition = 5
            node.name = "\(d.id)"
            decalLayer.addChild(node)
        }
    }

    private func syncItems(_ items: [EvidenceItem]) {
        let traceKeys = latestSnapshot?.traceSummaryByKey ?? [:]
        let matchedKeys = Set(latestSnapshot?.matchedLineageKeys ?? [])
        var activeFloorIDs = Set<String>()
        for item in items {
            guard case .floor(_, let x, let y) = item.location else { continue }
            activeFloorIDs.insert(item.id)
            let node: SKSpriteNode
            if let existing = itemNodes[item.id] {
                existing.position = CGPoint(x: x, y: y)
                existing.isHidden = false
                node = existing
            } else {
                let created = SKSpriteNode(texture: PixelArtFactory.makeItemTexture(colorHex: item.colorHex, kind: item.kind))
                created.size = CGSize(width: 18, height: 18)
                created.position = CGPoint(x: x, y: y)
                created.zPosition = 16
                let pulse = SKAction.repeatForever(.sequence([
                    .scale(to: 1.12, duration: 0.55),
                    .scale(to: 0.96, duration: 0.55)
                ]))
                created.run(pulse)
                itemLayer.addChild(created)
                itemNodes[item.id] = created
                node = created
            }
            let isDirty = traceKeys["item:\(item.id)"] != nil
            let isMatched = matchedKeys.contains("item:\(item.id)")
            let existingHalo = node.childNode(withName: "traceHalo")
            if isDirty && existingHalo == nil {
                let halo = SKShapeNode(circleOfRadius: 12)
                halo.name = "traceHalo"
                halo.strokeColor = PixelArtFactory.color(hex: "#F48FB1", alpha: 0.9)
                halo.lineWidth = 1.6
                halo.fillColor = .clear
                halo.zPosition = -1
                node.addChild(halo)
            } else {
                existingHalo?.isHidden = !isDirty
            }
            let existingMatch = node.childNode(withName: "lineageMatchRing")
            if isMatched {
                let ring: SKNode
                if let existing = existingMatch {
                    ring = existing
                } else {
                    let created = SKShapeNode(circleOfRadius: 17)
                    created.name = "lineageMatchRing"
                    created.strokeColor = PixelArtFactory.color(hex: "#18FFFF", alpha: 0.95)
                    created.fillColor = .clear
                    created.lineWidth = 2.0
                    created.zPosition = -2
                    created.run(.repeatForever(.sequence([
                        .group([.scale(to: 1.18, duration: 0.45), .fadeAlpha(to: 0.45, duration: 0.45)]),
                        .group([.scale(to: 0.96, duration: 0.45), .fadeAlpha(to: 1.0, duration: 0.45)])
                    ])))
                    node.addChild(created)
                    ring = created
                }
                ring.isHidden = false
            } else {
                existingMatch?.isHidden = true
            }
        }
        for (id, node) in itemNodes where !activeFloorIDs.contains(id) {
            node.isHidden = true
        }
    }

    private func syncActors(_ players: [PlayerView], isBlackout: Bool) {
        let matchedKeys = Set(latestSnapshot?.matchedLineageKeys ?? [])
        var seen = Set<String>()
        for p in players {
            seen.insert(p.id)
            let isVisiblePos = (p.x >= 0 && p.y >= 0)
            let container: SKNode
            if let existing = actorNodes[p.id] {
                container = existing
            } else {
                container = SKNode()
                container.zPosition = 22
                let focusRing = SKShapeNode(circleOfRadius: 23)
                focusRing.name = "focusRing"
                focusRing.strokeColor = PixelArtFactory.color(hex: "#18FFFF", alpha: 0.55)
                focusRing.fillColor = .clear
                focusRing.lineWidth = 2.0
                focusRing.zPosition = -2
                focusRing.isHidden = true
                container.addChild(focusRing)

                let lineageMatchRing = SKShapeNode(circleOfRadius: 28)
                lineageMatchRing.name = "lineageMatchRing"
                lineageMatchRing.strokeColor = PixelArtFactory.color(hex: "#18FFFF", alpha: 0.95)
                lineageMatchRing.fillColor = .clear
                lineageMatchRing.lineWidth = 2.2
                lineageMatchRing.zPosition = -3
                lineageMatchRing.isHidden = true
                lineageMatchRing.run(.repeatForever(.sequence([
                    .group([.scale(to: 1.14, duration: 0.45), .fadeAlpha(to: 0.35, duration: 0.45)]),
                    .group([.scale(to: 0.96, duration: 0.45), .fadeAlpha(to: 1.0, duration: 0.45)])
                ])))
                container.addChild(lineageMatchRing)

                let sprite = SKSpriteNode()
                sprite.name = "sprite"
                sprite.size = CGSize(width: 24, height: 36)
                container.addChild(sprite)

                let nameLabel = SKLabelNode()
                nameLabel.name = "label"
                nameLabel.fontName = "Menlo-Bold"
                nameLabel.fontSize = 9
                nameLabel.position = CGPoint(x: 0, y: 24)
                container.addChild(nameLabel)

                let actLabel = SKLabelNode()
                actLabel.name = "act"
                actLabel.fontName = "Menlo-Bold"
                actLabel.fontSize = 8
                actLabel.fontColor = PixelArtFactory.color(hex: "#FFAB91")
                actLabel.position = CGPoint(x: 0, y: 36)
                actLabel.isHidden = true
                container.addChild(actLabel)

                let eyeLabel = SKLabelNode(text: "👀")
                eyeLabel.name = "eyes"
                eyeLabel.fontSize = 11
                eyeLabel.position = CGPoint(x: 0, y: 2)
                eyeLabel.isHidden = true
                container.addChild(eyeLabel)

                let panicLabel = SKLabelNode(text: "❗💧")
                panicLabel.name = "panic"
                panicLabel.fontSize = 13
                panicLabel.position = CGPoint(x: 0, y: 36)
                panicLabel.isHidden = true
                container.addChild(panicLabel)

                let traceDot = SKLabelNode(text: "🧬")
                traceDot.name = "traceDot"
                traceDot.fontSize = 9
                traceDot.position = CGPoint(x: 16, y: 14)
                traceDot.isHidden = true
                container.addChild(traceDot)

                let gazeCone = SKShapeNode()
                gazeCone.name = "gazeCone"
                let wedge = CGMutablePath()
                let coneDist: CGFloat = 108.0
                let halfCone = CGFloat(VisibilitySystem.defaultHalfConeRadians)
                wedge.move(to: .zero)
                wedge.addArc(center: .zero, radius: coneDist, startAngle: -halfCone, endAngle: halfCone, clockwise: false)
                wedge.closeSubpath()
                gazeCone.path = wedge
                gazeCone.fillColor = PixelArtFactory.color(hex: "#FFE082", alpha: 0.08)
                gazeCone.strokeColor = PixelArtFactory.color(hex: "#FFE082", alpha: 0.14)
                gazeCone.lineWidth = 0.8
                gazeCone.zPosition = -4
                gazeCone.isHidden = true
                container.addChild(gazeCone)

                let otherChannelArc = SKShapeNode()
                otherChannelArc.name = "otherChannelArc"
                otherChannelArc.lineWidth = 3.0
                otherChannelArc.lineCap = .round
                otherChannelArc.fillColor = .clear
                otherChannelArc.zPosition = 5
                otherChannelArc.isHidden = true
                container.addChild(otherChannelArc)

                actorLayer.addChild(container)
                actorNodes[p.id] = container
            }

            guard isVisiblePos else {
                container.isHidden = true
                continue
            }
            container.isHidden = false

            let targetPos = CGPoint(x: p.x, y: p.y)
            let movedDist = hypot(targetPos.x - container.position.x, targetPos.y - container.position.y)
            if container.position == .zero {
                container.position = targetPos
            } else {
                if movedDist > 120 {
                    container.position = targetPos
                } else {
                    container.position = CGPoint(
                        x: container.position.x + (targetPos.x - container.position.x) * 0.45,
                        y: container.position.y + (targetPos.y - container.position.y) * 0.45
                    )
                }
            }

            if let role = scenario.meta.roles.first(where: { $0.id == p.roleId }),
               let sprite = container.childNode(withName: "sprite") as? SKSpriteNode {
                let stainKey = p.stains.map(\.rawValue).joined(separator: ",")
                let key = "\(role.id)|\(stainKey)|\(p.isDetective)"
                let tex: SKTexture
                if let cached = actorTextureCache[key] {
                    tex = cached
                } else {
                    tex = PixelArtFactory.makeCharacterTexture(role: role, stains: p.stains, isDetective: p.isDetective)
                    actorTextureCache[key] = tex
                }
                sprite.texture = tex
                sprite.xScale = cos(p.facingAngle) >= 0 ? 1 : -1
                if p.status == .dead {
                    sprite.alpha = 0.42
                    sprite.zRotation = .pi * 0.5
                } else if p.isHidden {
                    sprite.alpha = (p.id == localPlayerId) ? 0.35 : 0.05
                    sprite.zRotation = 0
                } else {
                    sprite.alpha = isBlackout && p.id != localPlayerId ? 0.15 : 1.0
                    if p.isPanicking {
                        // Frantic tremble when caught mid-task!
                        sprite.zRotation = CGFloat(sin(CACurrentMediaTime() * 42) * 0.18)
                    } else if movedDist > 1.5 {
                        // Tactile walking wobble (heavier if carrying items!)
                        let amp = p.carriedItemIds.isEmpty ? 0.07 : 0.13
                        sprite.zRotation = CGFloat(sin(CACurrentMediaTime() * 16) * amp)
                    } else {
                        sprite.zRotation = 0
                    }
                }
            }

            if let panic = container.childNode(withName: "panic") as? SKLabelNode {
                panic.isHidden = !p.isPanicking || p.status != .alive
                if p.isPanicking {
                    panic.position = CGPoint(x: CGFloat.random(in: -3...3), y: 36 + CGFloat.random(in: 0...4))
                }
            }

            if let traceDot = container.childNode(withName: "traceDot") as? SKLabelNode {
                traceDot.isHidden = p.traceKinds.isEmpty || (isBlackout && p.id != localPlayerId)
            }

            if let focusRing = container.childNode(withName: "focusRing") as? SKShapeNode {
                let showFocus = (p.id == localPlayerId && p.status == .alive)
                focusRing.isHidden = !showFocus
                if showFocus {
                    let ratio = CGFloat(max(0.0, min(1.0, p.focus / ScarcityEngine.maxFocus)))
                    let hex = ratio >= 0.55 ? "#18FFFF" : (ratio >= 0.25 ? "#FFD54F" : "#FF5252")
                    focusRing.strokeColor = PixelArtFactory.color(hex: hex, alpha: 0.25 + ratio * 0.55)
                    focusRing.lineWidth = 1.2 + ratio * 1.4
                    focusRing.setScale(0.86 + ratio * 0.20)
                }
            }

            if let matchRing = container.childNode(withName: "lineageMatchRing") as? SKShapeNode {
                let showMatch = matchedKeys.contains("player:\(p.id)") && !(isBlackout && p.id != localPlayerId)
                matchRing.isHidden = !showMatch
            }

            if let gazeCone = container.childNode(withName: "gazeCone") as? SKShapeNode {
                let showGaze = (p.id != localPlayerId && p.status == .alive && !p.isHidden && !isBlackout)
                gazeCone.isHidden = !showGaze
                if showGaze {
                    gazeCone.zRotation = CGFloat(p.facingAngle)
                }
            }

            if let otherArc = container.childNode(withName: "otherChannelArc") as? SKShapeNode {
                if p.id != localPlayerId, p.status == .alive, !p.isHidden, let prog = p.activeChannelProgress {
                    otherArc.isHidden = false
                    let startAngle = CGFloat.pi * 0.5
                    let endAngle = startAngle - CGFloat(prog) * CGFloat.pi * 2.0
                    let arc = CGMutablePath()
                    arc.addArc(center: .zero, radius: 24.0, startAngle: startAngle, endAngle: endAngle, clockwise: true)
                    otherArc.path = arc
                    switch p.activeChannelKind {
                    case .scrubTrace: otherArc.strokeColor = PixelArtFactory.color(hex: "#80DEEA", alpha: 0.85)
                    case .compareLineage: otherArc.strokeColor = PixelArtFactory.color(hex: "#EA80FC", alpha: 0.85)
                    case .smearFakeBlood, .tamperPolaroid: otherArc.strokeColor = PixelArtFactory.color(hex: "#FF7043", alpha: 0.85)
                    case .plantItem, .none: otherArc.strokeColor = PixelArtFactory.color(hex: "#FFD54F", alpha: 0.85)
                    }
                } else {
                    otherArc.isHidden = true
                }
            }

            if let label = container.childNode(withName: "label") as? SKLabelNode {
                let badge = p.isDetective ? "🏅" : (p.status == .jailed ? "⛓" : (p.status == .dead ? "👻" : ""))
                let mic = speakingPlayerIds.contains(p.id) ? "🔊" : ""
                let nick = p.displayName.replacingOccurrences(of: "[AI] ", with: "")
                let roleName = scenario.meta.roles.first(where: { $0.id == p.roleId })?.name
                let who = roleName.map { "\(nick)·\($0)" } ?? nick
                label.text = "\(mic)\(badge)\(who)"
                label.fontColor = speakingPlayerIds.contains(p.id)
                    ? PixelArtFactory.color(hex: "#69F0AE")
                    : ((p.id == localPlayerId) ? PixelArtFactory.color(hex: "#FFE082") : .white)
                label.isHidden = isBlackout && p.id != localPlayerId && !speakingPlayerIds.contains(p.id)
            }

            if let act = container.childNode(withName: "act") as? SKLabelNode {
                let phrase = p.visibleAct ?? ""
                act.text = phrase
                act.isHidden = phrase.isEmpty || (isBlackout && p.id != localPlayerId)
            }

            if let eyes = container.childNode(withName: "eyes") as? SKLabelNode {
                eyes.isHidden = !(isBlackout && p.status == .alive && p.id != localPlayerId) && !(p.isHidden && p.id == localPlayerId)
            }

            if p.id == localPlayerId {
                worldCamera.position = container.position
            }
        }
        for (id, node) in actorNodes where !seen.contains(id) {
            node.removeFromParent()
            actorNodes.removeValue(forKey: id)
        }
    }

    private func syncSilhouettes(_ blips: [SilhouetteBlip], isFlash: Bool) {
        silhouetteLayer.removeAllChildren()
        guard isFlash else { return }
        for b in blips {
            let body = SKSpriteNode(color: PixelArtFactory.color(hex: "#0A1526"), size: CGSize(width: 22, height: 34))
            body.position = CGPoint(x: b.x, y: b.y)
            body.zPosition = 62
            silhouetteLayer.addChild(body)
            if b.carryingItem {
                let prop = SKSpriteNode(color: PixelArtFactory.color(hex: "#FF3B30"), size: CGSize(width: 10, height: 14))
                prop.position = CGPoint(x: b.facingRight ? 12 : -12, y: 0)
                body.addChild(prop)
            }
        }
    }

    private func updateFog(snapshot: GameSnapshot) {
        let shouldShowFog = (snapshot.phase == .freeRoam)
        if !shouldShowFog {
            fogShapeNode.isHidden = true
            lightningOverlay.alpha = 0
            return
        }
        guard let me = snapshot.players.first(where: { $0.id == localPlayerId }), me.status == .alive else {
            fogShapeNode.isHidden = true
            lightningOverlay.alpha = 0
            return
        }
        fogShapeNode.isHidden = false
        let radius = snapshot.isBlackout ? (snapshot.isLightningFlash ? 1800.0 : 138.0) : 310.0
        var doorStateMap: [String: DoorState] = [:]
        for ds in snapshot.doors { doorStateMap[ds.id] = ds }
        let dynWalls = VisibilitySystem.dynamicWallSegments(staticWalls: walls, doors: scenario.map.doors, doorStates: doorStateMap)
        let poly: [Point2D]
        if snapshot.isLightningFlash {
            poly = VisibilitySystem.computeVisibilityPolygon(origin: Point2D(x: me.x, y: me.y), radius: radius, walls: dynWalls, rayCount: 72)
        } else {
            poly = VisibilitySystem.computeVisibilityPolygon(origin: Point2D(x: me.x, y: me.y), radius: radius, walls: dynWalls, rayCount: 72, facingAngle: me.facingAngle)
        }

        let path = CGMutablePath()
        let big = CGRect(x: -400, y: -400, width: scenario.map.worldWidth + 800, height: scenario.map.worldHeight + 800)
        // Outer rect CCW
        path.move(to: CGPoint(x: big.minX, y: big.minY))
        path.addLine(to: CGPoint(x: big.maxX, y: big.minY))
        path.addLine(to: CGPoint(x: big.maxX, y: big.maxY))
        path.addLine(to: CGPoint(x: big.minX, y: big.maxY))
        path.closeSubpath()
        // Inner visibility hole CW (nonzero winding rule cuts out cleanly in SKShapeNode)
        let reversedPoly = Array(poly.reversed())
        if let first = reversedPoly.first {
            path.move(to: CGPoint(x: first.x, y: first.y))
            for pt in reversedPoly.dropFirst() {
                path.addLine(to: CGPoint(x: pt.x, y: pt.y))
            }
            path.closeSubpath()
        }
        fogShapeNode.path = path
        fogShapeNode.fillColor = NSColor(
            calibratedRed: 0.02, green: 0.03, blue: 0.05,
            alpha: snapshot.isBlackout ? 0.94 : 0.72
        )

        lightningOverlay.alpha = snapshot.isLightningFlash ? 0.55 : 0.0
    }

    private func updateChannelArc(snapshot: GameSnapshot) {
        guard snapshot.phase == .freeRoam,
              let ch = snapshot.activeChannel,
              let me = snapshot.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive else {
            channelArcNode.isHidden = true
            return
        }
        channelArcNode.isHidden = false
        let r: CGFloat = 26.0
        let startAngle = CGFloat.pi * 0.5
        let endAngle = startAngle - CGFloat(ch.progress) * CGFloat.pi * 2.0
        let arc = CGMutablePath()
        arc.addArc(center: CGPoint(x: me.x, y: me.y), radius: r, startAngle: startAngle, endAngle: endAngle, clockwise: true)
        channelArcNode.path = arc
        switch ch.kind {
        case .scrubTrace: channelArcNode.strokeColor = PixelArtFactory.color(hex: "#80DEEA", alpha: 0.95)
        case .compareLineage: channelArcNode.strokeColor = PixelArtFactory.color(hex: "#EA80FC", alpha: 0.95)
        case .smearFakeBlood, .tamperPolaroid: channelArcNode.strokeColor = PixelArtFactory.color(hex: "#FF7043", alpha: 0.95)
        case .plantItem: channelArcNode.strokeColor = PixelArtFactory.color(hex: "#FFD54F", alpha: 0.95)
        }
    }

    // MARK: - Keyboard Handling (Local Event Monitor + ↑↓←→ / WASD — immune to SwiftUI focus loss!)

    private static let gameKeyCodes: Set<UInt16> = [123, 124, 125, 126, 0, 1, 2, 13, 3, 14, 49, 37, 12, 5, 40, 15, 46, 53, 8, 18, 19, 20, 35, 9, 11, 17, 7]

    private func spawnTaskSparks(at point: CGPoint, hex: String = "#FFD54F") {
        for _ in 0..<5 {
            let spark = SKSpriteNode(color: PixelArtFactory.color(hex: hex), size: CGSize(width: 4, height: 4))
            spark.position = point
            spark.zPosition = 78
            guidanceLayer.addChild(spark)
            let dx = CGFloat.random(in: -22...22)
            let dy = CGFloat.random(in: 8...28)
            spark.run(.sequence([
                .group([.moveBy(x: dx, y: dy, duration: 0.25), .fadeOut(withDuration: 0.25)]),
                .removeFromParent()
            ]))
        }
    }

    private func triggerCompareLineage(explicitTarget: (cat: String, id: String, pos: CGPoint)? = nil) {
        guard let snap = latestSnapshot, snap.phase == .freeRoam,
              let me = snap.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive else { return }
        let dirtyKeys = Set(snap.traceSummaryByKey.keys)
        var candidates: [(cat: String, id: String, pos: CGPoint, dist: Double)] = []
        for item in snap.items where dirtyKeys.contains("item:\(item.id)") {
            if case .floor(_, let ix, let iy) = item.location {
                let d = hypot(ix - me.x, iy - me.y)
                if d <= 125 { candidates.append(("item", item.id, CGPoint(x: ix, y: iy), d)) }
            }
        }
        for dDef in scenario.map.doors where dirtyKeys.contains("door:\(dDef.id)") {
            let d = hypot(dDef.x - me.x, dDef.y - me.y)
            if d <= 125 { candidates.append(("door", dDef.id, CGPoint(x: dDef.x, y: dDef.y), d)) }
        }
        for p in snap.players where p.id != me.id && p.status == .alive && p.x >= 0 && dirtyKeys.contains("player:\(p.id)") {
            let d = hypot(p.x - me.x, p.y - me.y)
            if d <= 125 { candidates.append(("player", p.id, CGPoint(x: p.x, y: p.y), d)) }
        }
        candidates.sort { $0.dist < $1.dist }

        let meHasTrace = dirtyKeys.contains("player:\(me.id)")
        if let explicit = explicitTarget {
            if meHasTrace {
                spawnTaskSparks(at: explicit.pos, hex: "#18FFFF")
                SoundManager.shared.play(.click, volume: 0.72)
                onCompareLineage?("player", me.id, explicit.cat, explicit.id)
                return
            } else if let other = candidates.first(where: { !($0.cat == explicit.cat && $0.id == explicit.id) }) {
                spawnTaskSparks(at: explicit.pos, hex: "#18FFFF")
                spawnTaskSparks(at: other.pos, hex: "#18FFFF")
                SoundManager.shared.play(.click, volume: 0.72)
                onCompareLineage?(explicit.cat, explicit.id, other.cat, other.id)
                return
            }
        }
        if meHasTrace, let first = candidates.first {
            spawnTaskSparks(at: first.pos, hex: "#18FFFF")
            SoundManager.shared.play(.click, volume: 0.72)
            onCompareLineage?("player", me.id, first.cat, first.id)
        } else if candidates.count >= 2 {
            spawnTaskSparks(at: candidates[0].pos, hex: "#18FFFF")
            spawnTaskSparks(at: candidates[1].pos, hex: "#18FFFF")
            SoundManager.shared.play(.click, volume: 0.72)
            onCompareLineage?(candidates[0].cat, candidates[0].id, candidates[1].cat, candidates[1].id)
        }
    }

    private func keyLabel(_ code: UInt16) -> String {
        switch code {
        case 126: return "↑"
        case 125: return "↓"
        case 123: return "←"
        case 124: return "→"
        case 13: return "W"
        case 1: return "S"
        case 0: return "A"
        case 2: return "D"
        case 3: return "F"
        case 14: return "E"
        case 49: return "Space"
        case 37: return "L"
        case 12: return "Q"
        case 5: return "G"
        case 40: return "K"
        case 15: return "R"
        case 46: return "M"
        case 53: return "Esc"
        case 9: return "V"
        case 11: return "B"
        case 17: return "T"
        case 7: return "X"
        default: return "\(code)"
        }
    }

    @discardableResult
    private func handleKeyDownEvent(_ event: NSEvent) -> Bool {
        let code = event.keyCode
        guard Self.gameKeyCodes.contains(code) else { return false }
        let wasDown = pressedKeys.contains(code)
        pressedKeys.insert(code)

        if !wasDown && !event.isARepeat {
            let phaseText = latestSnapshot?.phase.rawValue ?? "nil"
            GameLogger.shared.debug("INPUT", "keyDown code=\(code)(\(keyLabel(code))) phase=\(phaseText)")
        }

        // Immediate single step when first pressing a movement key for snappy feel
        if !wasDown && (code == 123 || code == 124 || code == 125 || code == 126 || code == 0 || code == 1 || code == 2 || code == 13) {
            emitMovementIfNeeded(currentTime: CACurrentMediaTime(), forceImmediate: true)
            return true
        }

        guard !event.isARepeat else { return true }
        switch code {
        case 3, 14: // F or E: primary context / start or resume secret task
            onPrimaryAction?()
        case 49: // Space: hide / exit container
            onHideToggle?()
        case 37: // L: lock / unlock nearby door
            onLockDoor?()
        case 12: // Q: wipe own blood/soot stains
            onWipeSelf?()
        case 5: // G: plant item on nearby player
            onPlantPocket?()
        case 40: // K: kill nearby player (killer only)
            onKillNearest?()
        case 15: // R: ring roundtable bell
            onRingBell?()
        case 46: // M: toggle voice chat microphone
            onToggleMic?()
        case 8: // C: toggle camera viewfinder mode!
            if latestSnapshot?.players.first(where: { $0.id == localPlayerId })?.status == .alive {
                isViewfinderActive.toggle()
            } else {
                onSnapPhoto?()
            }
        case 18: // 1: instant confront demand with Polaroid
            onConfrontDemand?()
        case 19: // 2: tear Polaroid & forgive
            onConfrontForgive?()
        case 20, 35: // 3 / P: propose plastic alliance pact
            onProposePact?()
        case 9: // V: equip fake shoe cover near shoeRack
            onFakeShoeCover?()
        case 11: // B: ghost behind-the-back boo scare
            onGhostBoo?()
        case 17: // T: toss distraction pebble toward mouse cursor to emit fake sound ripple
            onTossDistraction?(Double(lastMouseWorld.x), Double(lastMouseWorld.y))
        case 7: // X: compare residue lineage against nearest visible dirty entity
            triggerCompareLineage()
        case 53: // Esc: cancel viewfinder, trace ring, or channeling task
            if isViewfinderActive {
                isViewfinderActive = false
            } else if !traceRingNode.isHidden {
                hideTraceRing()
            } else {
                onCancelTask?()
            }
        default:
            break
        }
        return true
    }

    // MARK: - Direct Mouse Controls (Viewfinder, Scrubbing Blood, Ghost Slingshot & Door Tug)

    public override func mouseMoved(with event: NSEvent) {
        let pt = event.location(in: self)
        lastMouseWorld = pt
        // Stationary mouse-look: smoothly rotate flashlight/vision cone toward cursor during freeRoam
        if let snap = latestSnapshot, snap.phase == .freeRoam,
           let me = snap.players.first(where: { $0.id == localPlayerId }),
           me.status == .alive, !isPullingSlingshot, tuggingDoorId == nil {
            let dx = Double(pt.x) - me.x
            let dy = Double(pt.y) - me.y
            if hypot(dx, dy) > 16.0 {
                let angle = atan2(dy, dx)
                let now = CACurrentMediaTime()
                var delta = angle - lastSentFacingAngle
                while delta > Double.pi { delta -= Double.pi * 2.0 }
                while delta < -Double.pi { delta += Double.pi * 2.0 }
                if (now - lastSentFacingTime) >= 0.07 && abs(delta) > 0.08 {
                    lastSentFacingTime = now
                    lastSentFacingAngle = angle
                    onSetFacing?(angle)
                }
            }
        }
        if isViewfinderActive {
            viewfinderNode.position = pt
            hoverBoxNode.isHidden = true
            return
        }
        updateHoverHighlight(at: pt)
    }

    public override func mouseDown(with event: NSEvent) {
        guard let snap = latestSnapshot, snap.phase == .freeRoam,
              let me = snap.players.first(where: { $0.id == localPlayerId }) else { return }
        let pt = event.location(in: self)
        lastMouseWorld = pt

        // 1. Viewfinder shutter click!
        if isViewfinderActive && me.status == .alive {
            cameraFlashOverlay.alpha = 0.85
            cameraFlashOverlay.run(.fadeOut(withDuration: 0.22))
            SoundManager.shared.play(.shutterLeverage, volume: 0.85)
            isViewfinderActive = false
            onSnapPhotoAimed?(Double(pt.x), Double(pt.y))
            return
        }

        // 2. Dead/Jailed: click directly on any door to grab & tug it, or drag anywhere to slingshot a paper plane!
        if me.status != .alive {
            if let door = scenario.map.doors.first(where: { hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 50 }) {
                tuggingDoorId = door.id
                SoundManager.shared.play(.doorRattle, volume: 0.85)
                onGhostDoorTug?(door.id, true)
                return
            }
            isPullingSlingshot = true
            updateSlingshotPreview(from: CGPoint(x: me.x, y: me.y), dragPoint: pt)
            return
        }

        // 2a. Trace radial ring icon clicks (🔍 inspect / 🧼 scrub / 🧬 compare)
        if !traceRingNode.isHidden {
            if handleTraceRingClick(at: pt) {
                return
            }
            hideTraceRing()
        }

        // 2b. Alive Shift-click: compare residue lineage directly on clicked dirty entity (zero text card!)
        if me.status == .alive && event.modifierFlags.contains(.shift) {
            if let dirty = dirtyEntity(at: pt, in: snap) {
                triggerCompareLineage(explicitTarget: dirty)
                return
            }
        }

        // 2c. Alive direct-click on another dirty player opens diegetic 3-icon trace ring
        if let target = snap.players.first(where: { $0.id != me.id && $0.status == .alive && $0.x >= 0 && hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 28 }),
           snap.traceSummaryByKey["player:\(target.id)"] != nil {
            if hypot(target.x - me.x, target.y - me.y) <= 135 {
                showTraceRing(category: "player", id: target.id, at: CGPoint(x: target.x, y: target.y))
            } else {
                pulseHighlight(at: CGPoint(x: target.x, y: target.y), label: "走近查看痕迹")
            }
            return
        }

        // 3. Alive direct-click: floor item pickup (must click on the item itself!)
        if let item = snap.items.first(where: {
            if case .floor(_, let ix, let iy) = $0.location { return hypot(ix - Double(pt.x), iy - Double(pt.y)) <= 28 }
            return false
        }) {
            if case .floor(_, let ix, let iy) = item.location {
                if hypot(ix - me.x, iy - me.y) <= 108 {
                    spawnTaskSparks(at: CGPoint(x: ix, y: iy))
                    SoundManager.shared.play(.click, volume: 0.72)
                    onClickPickupItem?(item.id)
                } else {
                    pulseHighlight(at: CGPoint(x: ix, y: iy), label: "走近一点拾取")
                }
                return
            }
        }

        // 4. Direct-click container to take an item out
        if let c = scenario.map.containers.first(where: { hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 36 }) {
            if let cItem = snap.items.first(where: { $0.location == .container(containerId: c.id) }) {
                if hypot(c.x - me.x, c.y - me.y) <= 108 {
                    spawnTaskSparks(at: CGPoint(x: c.x, y: c.y))
                    SoundManager.shared.play(.click, volume: 0.72)
                    onClickTakeFromContainer?(cItem.id, c.id)
                } else {
                    pulseHighlight(at: CGPoint(x: c.x, y: c.y), label: "走近一点拉开")
                }
                return
            }
        }

        // 5. Direct-click fixture (opens tactile clock dial / breaker lever / rings bell / hints drag-to-burn)
        if let f = scenario.map.fixtures.first(where: { hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 40 }) {
            if hypot(f.x - me.x, f.y - me.y) <= 108 {
                if f.hasCapability(.destroyStation) {
                    pulseHighlight(at: CGPoint(x: f.x, y: f.y), label: "把道具拖到这里销毁")
                } else if f.hasCapability(.dropOff) {
                    pulseHighlight(at: CGPoint(x: f.x, y: f.y), label: "把道具拖到这里交付")
                } else {
                    SoundManager.shared.play(.click, volume: 0.75)
                    onClickFixture?(f)
                }
            } else {
                pulseHighlight(at: CGPoint(x: f.x, y: f.y), label: "走近一点操作")
            }
            return
        }

        // 6. Direct-click door to lock / unlock
        if let d = scenario.map.doors.first(where: { hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 38 }) {
            if hypot(d.x - me.x, d.y - me.y) <= 98 {
                let locked = snap.doors.first(where: { $0.id == d.id })?.isLocked ?? false
                SoundManager.shared.play(.doorRattle, volume: 0.75)
                onClickDoor?(d.id, !locked)
            } else {
                pulseHighlight(at: CGPoint(x: d.x, y: d.y), label: "走近一点开关门")
            }
            return
        }

        // 7. Alive: open trace ring on dirty container/fixture fallback before decal scrub
        if let dirty = dirtyEntity(at: pt, in: snap), (dirty.cat == "container" || dirty.cat == "fixture" || dirty.cat == "player") {
            if hypot(Double(dirty.pos.x) - me.x, Double(dirty.pos.y) - me.y) <= 135 {
                showTraceRing(category: dirty.cat, id: dirty.id, at: dirty.pos)
            } else {
                pulseHighlight(at: dirty.pos, label: "走近查看痕迹")
            }
            return
        }

        // 8. Alive: start rag-scrubbing a floor decal directly under the cursor!
        scrubLastPoint = pt
        tryScrubDecal(at: pt, me: me, snap: snap, force: true)
    }

    public override func rightMouseDown(with event: NSEvent) {
        guard let snap = latestSnapshot, snap.phase == .freeRoam,
              let me = snap.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive else { return }
        let pt = event.location(in: self)
        lastMouseWorld = pt
        if let dirty = dirtyEntity(at: pt, in: snap) {
            if hypot(Double(dirty.pos.x) - me.x, Double(dirty.pos.y) - me.y) <= 140 {
                showTraceRing(category: dirty.cat, id: dirty.id, at: dirty.pos)
            } else {
                pulseHighlight(at: dirty.pos, label: "走近查看痕迹")
            }
        } else {
            hideTraceRing()
        }
    }

    public func pulseNearestInteractable() {
        guard let snap = latestSnapshot, snap.phase == .freeRoam,
              let me = snap.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive else { return }
        if let item = snap.items.first(where: {
            if case .floor(_, let ix, let iy) = $0.location { return hypot(ix - me.x, iy - me.y) <= 115 }
            return false
        }), case .floor(_, let ix, let iy) = item.location {
            pulseHighlight(at: CGPoint(x: ix, y: iy), label: "🖱 点击拾取【\(item.name)】")
            return
        }
        if let d = snap.decals.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 115 }) {
            pulseHighlight(at: CGPoint(x: d.x, y: d.y), label: "🧽 按住鼠标来回擦除")
            return
        }
        if let c = scenario.map.containers.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 115 }),
           snap.items.contains(where: { $0.location == .container(containerId: c.id) }) {
            pulseHighlight(at: CGPoint(x: c.x, y: c.y), label: "🖱 点击拉开【\(c.name)】")
            return
        }
        if let f = scenario.map.fixtures.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 115 }) {
            let hint: String
            if f.hasCapability(.clockTamper) { hint = "🖱 点击拨动挂钟" }
            else if f.hasCapability(.powerSwitch) { hint = "🖱 点击拉开电闸" }
            else if f.hasCapability(.destroyStation) { hint = "🔥 把道具拖到这里销毁" }
            else if f.hasCapability(.dropOff) { hint = "📥 把道具拖到这里交付" }
            else if f.hasCapability(.meetingBell) { hint = "🖱 点击摇响铜铃" }
            else if f.hasCapability(.disguiseStation) { hint = "🖱 点击更换鞋套" }
            else { hint = "🖱 点击交互" }
            pulseHighlight(at: CGPoint(x: f.x, y: f.y), label: hint)
            return
        }
        if let d = scenario.map.doors.first(where: { hypot($0.x - me.x, $0.y - me.y) <= 105 }) {
            pulseHighlight(at: CGPoint(x: d.x, y: d.y), label: "🖱 点击门锁开关")
        }
    }

    public func pulseHighlight(at pt: CGPoint, label: String) {
        let ring = SKShapeNode(circleOfRadius: 18)
        ring.strokeColor = PixelArtFactory.color(hex: "#FFD54F", alpha: 0.95)
        ring.fillColor = .clear
        ring.lineWidth = 2.2
        ring.position = pt
        ring.zPosition = 82
        guidanceLayer.addChild(ring)
        ring.run(.sequence([
            .group([.scale(to: 1.9, duration: 0.45), .fadeOut(withDuration: 0.45)]),
            .removeFromParent()
        ]))
        let tip = SKLabelNode(fontNamed: "Menlo-Bold")
        tip.text = label
        tip.fontSize = 11
        tip.fontColor = PixelArtFactory.color(hex: "#FFF59D")
        tip.position = CGPoint(x: pt.x, y: pt.y + 24)
        tip.zPosition = 83
        guidanceLayer.addChild(tip)
        tip.run(.sequence([
            .group([.moveBy(x: 0, y: 14, duration: 1.25), .sequence([.wait(forDuration: 0.75), .fadeOut(withDuration: 0.5)])]),
            .removeFromParent()
        ]))
    }

    private func updateHoverHighlight(at pt: CGPoint) {
        guard let snap = latestSnapshot, snap.phase == .freeRoam,
              let me = snap.players.first(where: { $0.id == localPlayerId }),
              me.status == .alive else {
            hoverBoxNode.isHidden = true
            return
        }
        let showBox: (CGPoint, CGFloat, String) -> Void = { pos, rad, text in
            self.hoverBoxNode.path = CGPath(roundedRect: CGRect(x: -rad, y: -rad, width: rad * 2, height: rad * 2), cornerWidth: 6, cornerHeight: 6, transform: nil)
            self.hoverBoxNode.position = pos
            self.hoverLabelNode.text = text
            self.hoverLabelNode.position = CGPoint(x: 0, y: rad + 5)
            self.hoverBoxNode.isHidden = false
        }
        let dirtyKeys = Set(snap.traceSummaryByKey.keys)
        if let item = snap.items.first(where: {
            if case .floor(_, let ix, let iy) = $0.location { return hypot(ix - Double(pt.x), iy - Double(pt.y)) <= 28 }
            return false
        }), case .floor(_, let ix, let iy) = item.location {
            let traceCue = dirtyKeys.contains("item:\(item.id)") ? "·右键🧬" : ""
            showBox(CGPoint(x: ix, y: iy), 16, (hypot(ix - me.x, iy - me.y) <= 108 ? "🖱拾取" : "走近拾取") + traceCue)
            return
        }
        if let target = snap.players.first(where: { $0.id != me.id && $0.status == .alive && $0.x >= 0 && hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 28 }),
           dirtyKeys.contains("player:\(target.id)") {
            showBox(CGPoint(x: target.x, y: target.y), 20, "🧬点击痕环")
            return
        }
        if let d = snap.decals.first(where: { hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 26 }) {
            showBox(CGPoint(x: d.x, y: d.y), 16, hypot(d.x - me.x, d.y - me.y) <= 105 ? "🧽拖擦" : "走近擦")
            return
        }
        if let c = scenario.map.containers.first(where: { hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 36 }),
           snap.items.contains(where: { $0.location == .container(containerId: c.id) }) {
            let traceCue = dirtyKeys.contains("container:\(c.id)") ? "·右键🧬" : ""
            showBox(CGPoint(x: c.x, y: c.y), 22, "🖱拉开" + traceCue)
            return
        }
        if let f = scenario.map.fixtures.first(where: { hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 40 }) {
            let txt: String
            if f.hasCapability(.clockTamper) { txt = "🕰点击拨表" }
            else if f.hasCapability(.powerSwitch) { txt = "⚡️点击拉闸" }
            else if f.hasCapability(.destroyStation) { txt = "🔥拖入销毁" }
            else if f.hasCapability(.dropOff) { txt = "📥拖入交付" }
            else if f.hasCapability(.meetingBell) { txt = "🔔点击摇铃" }
            else if f.hasCapability(.disguiseStation) { txt = "👢点击鞋架" }
            else { txt = "🖱交互" }
            let traceCue = dirtyKeys.contains("fixture:\(f.id)") ? "·右键🧬" : ""
            showBox(CGPoint(x: f.x, y: f.y), 24, txt + traceCue)
            return
        }
        if let d = scenario.map.doors.first(where: { hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 36 }) {
            let traceCue = dirtyKeys.contains("door:\(d.id)") ? "·右键🧬" : ""
            showBox(CGPoint(x: d.x, y: d.y), 22, "🚪开关" + traceCue)
            return
        }
        hoverBoxNode.isHidden = true
    }

    public override func mouseDragged(with event: NSEvent) {
        guard let snap = latestSnapshot, snap.phase == .freeRoam,
              let me = snap.players.first(where: { $0.id == localPlayerId }) else { return }
        let pt = event.location(in: self)
        lastMouseWorld = pt

        if isViewfinderActive {
            viewfinderNode.position = pt
            return
        }
        if me.status != .alive {
            if isPullingSlingshot {
                updateSlingshotPreview(from: CGPoint(x: me.x, y: me.y), dragPoint: pt)
            }
            return
        }
        if let prev = scrubLastPoint, hypot(pt.x - prev.x, pt.y - prev.y) >= 8 {
            scrubLastPoint = pt
            tryScrubDecal(at: pt, me: me, snap: snap, force: false)
        }
    }

    public override func mouseUp(with event: NSEvent) {
        let pt = event.location(in: self)
        if let doorId = tuggingDoorId {
            tuggingDoorId = nil
            onGhostDoorTug?(doorId, false)
            return
        }
        if isPullingSlingshot {
            isPullingSlingshot = false
            slingshotLineNode.isHidden = true
            guard let me = latestSnapshot?.players.first(where: { $0.id == localPlayerId }) else { return }
            let dx = me.x - Double(pt.x)
            let dy = me.y - Double(pt.y)
            let pullDist = hypot(dx, dy)
            if pullDist >= 18 {
                let angle = atan2(dy, dx)
                let power = min(1.0, max(0.35, pullDist / 140.0))
                SoundManager.shared.play(.paperWhoosh, volume: 0.85)
                onGhostSlingshot?(angle, power)
            }
            return
        }
        scrubLastPoint = nil
    }

    private func updateSlingshotPreview(from origin: CGPoint, dragPoint: CGPoint) {
        let dx = origin.x - dragPoint.x
        let dy = origin.y - dragPoint.y
        let pullDist = min(140.0, hypot(dx, dy))
        let angle = atan2(dy, dx)
        let launchEnd = CGPoint(x: origin.x + cos(angle) * (pullDist * 1.35 + 24), y: origin.y + sin(angle) * (pullDist * 1.35 + 24))
        let path = CGMutablePath()
        path.move(to: dragPoint)
        path.addLine(to: origin)
        path.addLine(to: launchEnd)
        slingshotLineNode.path = path.copy(dashingWithPhase: 0, lengths: [6, 5])
        slingshotLineNode.isHidden = false
    }

    private func tryScrubDecal(at pt: CGPoint, me: PlayerView, snap: GameSnapshot, force: Bool) {
        let now = CACurrentMediaTime()
        guard force || (now - lastScrubTime >= 0.14) else { return }
        guard let decal = snap.decals.first(where: {
            hypot($0.x - Double(pt.x), $0.y - Double(pt.y)) <= 34 && hypot($0.x - me.x, $0.y - me.y) <= 105
        }) else { return }
        lastScrubTime = now
        onScrubDecal?(decal.id, 0.24)
        // Soap/rag puff feedback right under the cursor!
        for _ in 0..<3 {
            let puff = SKShapeNode(circleOfRadius: CGFloat.random(in: 2.5...5.0))
            puff.fillColor = NSColor(calibratedWhite: 0.96, alpha: 0.78)
            puff.strokeColor = .clear
            puff.position = CGPoint(x: pt.x + CGFloat.random(in: -8...8), y: pt.y + CGFloat.random(in: -8...8))
            puff.zPosition = 77
            rippleLayer.addChild(puff)
            puff.run(.sequence([
                .group([.scale(to: 1.8, duration: 0.25), .fadeOut(withDuration: 0.25)]),
                .removeFromParent()
            ]))
        }
    }

    @discardableResult
    private func handleKeyUpEvent(_ event: NSEvent) -> Bool {
        let code = event.keyCode
        guard Self.gameKeyCodes.contains(code) else { return false }
        pressedKeys.remove(code)
        return true
    }

    public override func keyDown(with event: NSEvent) {
        if !handleKeyDownEvent(event) {
            super.keyDown(with: event)
        }
    }

    public override func keyUp(with event: NSEvent) {
        if !handleKeyUpEvent(event) {
            super.keyUp(with: event)
        }
    }

    private func emitMovementIfNeeded(currentTime: TimeInterval, forceImmediate: Bool = false) {
        guard latestSnapshot?.phase == .freeRoam else {
            if !pressedKeys.isEmpty && forceImmediate {
                GameLogger.shared.warn("INPUT", "忽略移动输入：当前阶段为 \(latestSnapshot?.phase.rawValue ?? "nil")")
            }
            return
        }
        var dx = 0.0
        var dy = 0.0
        if pressedKeys.contains(126) || pressedKeys.contains(13) { dy += 1 } // Up / W
        if pressedKeys.contains(125) || pressedKeys.contains(1)  { dy -= 1 } // Down / S
        if pressedKeys.contains(123) || pressedKeys.contains(0)  { dx -= 1 } // Left / A
        if pressedKeys.contains(124) || pressedKeys.contains(2)  { dx += 1 } // Right / D

        guard dx != 0 || dy != 0 else { return }
        if forceImmediate || (currentTime - moveTimer >= 0.05) {
            moveTimer = currentTime
            if currentTime - lastMoveLogTime >= 0.45 {
                lastMoveLogTime = currentTime
                let me = latestSnapshot?.players.first(where: { $0.id == localPlayerId })
                GameLogger.shared.debug("MOVE", "发送移动 dx=\(dx) dy=\(dy) 当前位置=(\(Int(me?.x ?? -1)),\(Int(me?.y ?? -1))) 房间=\(me?.roomId ?? "?")")
            }
            onMoveInput?(dx, dy)
            SoundManager.shared.playFootstep()
        }
    }

    public override func update(_ currentTime: TimeInterval) {
        updateRain()
        emitMovementIfNeeded(currentTime: CACurrentMediaTime(), forceImmediate: false)
    }
}
