import Foundation

/// Human-like AI runner: bots pursue their secret victim-linked tasks, blackmail witnesses,
/// respond to pacts/offers, rip buttons on death, slam Polaroid photos & Shout OBJECTION in roundtable!
public struct BotRunner: Sendable {
    private var waypoints: [String: Point2D] = [:]
    private var decisionCooldown: [String: Double] = [:]
    private var beliefs: [String: ActorBeliefState] = [:]
    private var processedBeliefEvents: [String: Set<String>] = [:]
    private var lastMatchTime: Double = -1.0

    public init() {}

    public mutating func reset() {
        waypoints.removeAll()
        decisionCooldown.removeAll()
        beliefs.removeAll()
        processedBeliefEvents.removeAll()
        lastMatchTime = -1.0
    }

    public func beliefState(for botId: String) -> ActorBeliefState {
        beliefs[botId] ?? ActorBeliefState()
    }

    public mutating func step(engine: MatchEngine, dt: Double) async {
        let phaseNow = await engine.currentPhase()
        if phaseNow == .lobby {
            if !beliefs.isEmpty || !processedBeliefEvents.isEmpty || !waypoints.isEmpty {
                reset()
            }
            return
        }

        let ids = await engine.allPlayerIDs()
        let scenario = await engine.currentScenario()
        var resetChecked = false

        for id in ids {
            let phase = await engine.currentPhase()
            guard let p = await engine.playerState(id: id), p.isBot else { continue }
            decisionCooldown[id, default: 0] -= dt

            // Immediate 2.5s Last-Breath reaction when killed!
            let snap = await engine.snapshot(for: id)
            if !resetChecked {
                resetChecked = true
                if lastMatchTime >= 0 && snap.matchTime < lastMatchTime {
                    reset()
                }
                lastMatchTime = snap.matchTime
            }
            if let lb = snap.lastBreath, !lb.triggered {
                if Int.random(in: 0..<100) < 60 {
                    _ = await engine.handleCommand(.struggleLastBreath, from: id)
                }
                continue
            }

            // Update persistent subjective belief state using deduplicated one-shot events + passive cooling.
            var botBelief = BeliefStateEngine.apply(.passiveDecay(dt: dt), to: beliefs[id] ?? ActorBeliefState(), selfId: id)
            var seen = processedBeliefEvents[id] ?? []
            let nameToId = Dictionary(snap.players.map { ($0.displayName, $0.id) }, uniquingKeysWith: { a, _ in a })

            for obs in snap.observedFacts where obs.confidence >= 0.56 && !obs.isBlurred {
                let key = "obs:\(obs.factId)"
                if seen.insert(key).inserted, let aid = nameToId[obs.subjectLabel] {
                    let isHot = (obs.verbLabel == "篡改时间" || obs.verbLabel == "拉动电闸" || obs.verbLabel == "下手灭口" || obs.verbLabel == "擦拭痕迹")
                    if isHot {
                        botBelief = BeliefStateEngine.apply(.observedSuspiciousAct(actorId: aid, weight: 22.0 * obs.confidence), to: botBelief, selfId: id)
                    }
                }
            }
            for sig in snap.diffusedSignals where sig.hopCount >= 1 {
                if sig.isMutated, let mutator = sig.chain.last, mutator != id {
                    let key = "sigm:\(sig.id)"
                    if seen.insert(key).inserted {
                        botBelief = BeliefStateEngine.apply(.mutatedRumorHeard(actorId: mutator, weight: 18.0), to: botBelief, selfId: id)
                    }
                } else if !sig.isMutated, let relayActor = sig.chain.last, relayActor != id {
                    let key = "sigf:\(sig.id)"
                    if seen.insert(key).inserted {
                        botBelief = BeliefStateEngine.apply(.allySupported(actorId: relayActor, weight: 8.0), to: botBelief, selfId: id)
                    }
                }
            }
            for impId in snap.impossibleTransitPlayerIds where impId != id {
                let key = "imp:\(impId)"
                if seen.insert(key).inserted {
                    botBelief = BeliefStateEngine.apply(.contradictionFlagged(actorId: impId, weight: 32.0), to: botBelief, selfId: id)
                }
            }
            for mKey in snap.matchedLineageKeys where mKey.hasPrefix("player:") {
                let aid = String(mKey.dropFirst("player:".count))
                if aid != id {
                    let key = "lin:\(aid)"
                    if seen.insert(key).inserted {
                        botBelief = BeliefStateEngine.apply(.lineageMatched(actorId: aid, weight: 26.0), to: botBelief, selfId: id)
                    }
                }
            }
            for c in snap.contracts where c.status == .breached {
                let breaker = c.counterpartyId
                if breaker != id {
                    let key = "ctrb:\(c.id)"
                    if seen.insert(key).inserted {
                        botBelief = BeliefStateEngine.apply(.contractBreached(actorId: breaker, weight: 30.0), to: botBelief, selfId: id)
                    }
                }
            }
            for pact in snap.secretPacts where pact.status == "active" {
                let allyId = (pact.proposerId == id) ? pact.targetId : pact.proposerId
                if allyId != id {
                    let key = "pact:\(pact.id)"
                    if seen.insert(key).inserted {
                        botBelief = BeliefStateEngine.apply(.allySupported(actorId: allyId, weight: 18.0), to: botBelief, selfId: id)
                    }
                }
            }
            beliefs[id] = botBelief
            processedBeliefEvents[id] = seen

            if decisionCooldown[id, default: 0] > 0 {
                // Smoothly walk toward active waypoint during freeRoam (hold still while channeling!)
                if phase == .freeRoam, p.status == .alive, snap.activeChannel == nil, let target = waypoints[id] {
                    let dx = target.x - p.x
                    let dy = target.y - p.y
                    if hypot(dx, dy) > 16 {
                        _ = await engine.handleCommand(.move(dx: dx, dy: dy), from: id)
                    }
                }
                continue
            }

            switch phase {
            case .introElectDetective:
                if snap.detectiveVotes[id] == nil {
                    // Killer bot tries to grab Detective badge 50% of the time!
                    let targetId = (p.isKiller && Int.random(in: 0..<100) < 50) ? id : (ids.randomElement() ?? id)
                    _ = await engine.handleCommand(.voteDetective(targetPlayerId: targetId), from: id)
                }
                decisionCooldown[id] = Double.random(in: 0.8...2.0)

            case .freeRoam:
                if p.status == .dead || p.status == .jailed {
                    if p.ghostBet == nil, Int.random(in: 0..<100) < 35, let bet = GhostBetKind.allCases.randomElement() {
                        _ = await engine.handleCommand(.placeGhostBet(kind: bet), from: id)
                    }
                    let roll = Int.random(in: 0..<100)
                    if roll < 28 {
                        _ = await engine.handleCommand(.ghostThrowPaperPlane(angle: Double.random(in: 0...(Double.pi * 2)), power: Double.random(in: 0.45...1.0), templateIndex: Int.random(in: 0..<3)), from: id)
                    } else if roll < 50 {
                        _ = await engine.handleCommand(.ghostBooNearest, from: id)
                    } else if roll < 78, let f = scenario.map.fixtures.randomElement() {
                        _ = await engine.handleCommand(.ghostHaunt(fixtureId: f.id), from: id)
                    }
                    decisionCooldown[id] = Double.random(in: 4.0...7.2)
                    continue
                }

                // 1. Respond to pending BlackmailOffers & SecretPacts strategically!
                let holdingDirty = snap.items.contains {
                    $0.location == .player(playerId: id) && ($0.tags.contains("bloody") || $0.tags.contains("incriminating") || $0.tags.contains("stolenCandidate") || $0.tags.contains("murderWeapon"))
                }
                for offer in snap.blackmailOffers where offer.toPlayerId == id && offer.status == "pending" {
                    let acceptChance = (holdingDirty || !p.objectiveCompleted) ? 68 : 35
                    _ = await engine.handleCommand(.respondBlackmailOffer(offerId: offer.id, accept: Int.random(in: 0..<100) < acceptChance), from: id)
                }
                for pact in snap.secretPacts where pact.targetId == id && pact.status == "pending" {
                    let acceptChance = p.isKiller ? 80 : 65 // Killers love fake alliances!
                    _ = await engine.handleCommand(.respondPact(pactId: pact.id, accept: Int.random(in: 0..<100) < acceptChance), from: id)
                }
                // Respond to universal stake-and-breach contracts!
                for contract in snap.contracts where contract.counterpartyId == id && contract.status == .proposed {
                    let proposerCred = snap.players.first(where: { $0.id == contract.proposerId })?.credibility ?? 2
                    let acceptChance = p.isKiller ? 72 : (proposerCred >= 2 ? 68 : 32)
                    _ = await engine.handleCommand(.respondContract(contractId: contract.id, accept: Int.random(in: 0..<100) < acceptChance), from: id)
                }
                // Dynamic Risk-Reward urgency stance driven by stress, blackout, and entropy!
                let desiredUrgency: ActionUrgency
                if p.stress >= 62 || snap.entropyPhase == .meltdown {
                    desiredUrgency = .rushed
                } else if snap.isBlackout || p.stains.contains(.bloodSleeve) || (p.isKiller && holdingDirty) {
                    desiredUrgency = .stealth
                } else {
                    desiredUrgency = .normal
                }
                if p.urgency != desiredUrgency && Int.random(in: 0..<100) < 40 {
                    _ = await engine.handleCommand(.setActionUrgency(urgency: desiredUrgency), from: id)
                }
                // Respect active wind-up channel: stand still to finish, or panic-cancel if someone walks right up during a risky act!
                if let ch = snap.activeChannel {
                    let risky = (ch.kind == .smearFakeBlood || ch.kind == .plantItem || ch.kind == .tamperPolaroid)
                    let closeWitness = snap.players.contains { $0.id != id && $0.status == .alive && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < 62 }
                    if risky && closeWitness && Int.random(in: 0..<100) < 45 {
                        _ = await engine.handleCommand(.cancelActionChannel, from: id)
                    }
                    decisionCooldown[id] = 0.25
                    continue
                }
                // Trace awareness: scrub residue traces off self before walking into crowds, or inspect/compare dirty nearby objects!
                if let meView = snap.players.first(where: { $0.id == id }),
                   !meView.traceKinds.isEmpty,
                   Int.random(in: 0..<100) < 35 {
                    _ = await engine.handleCommand(.startActionChannel(kind: .scrubTrace, targetCategory: "player", targetId: id), from: id)
                } else if !p.isKiller,
                          p.focus >= 20,
                          let dirtyKey = snap.traceSummaryByKey.keys.first(where: { $0.hasPrefix("door:") || $0.hasPrefix("item:") }),
                          Int.random(in: 0..<100) < 22 {
                    let parts = dirtyKey.split(separator: ":", maxSplits: 1).map(String.init)
                    if parts.count == 2 {
                        let dirtyKeys = Array(snap.traceSummaryByKey.keys.filter { $0 != dirtyKey })
                        if p.focus >= 25,
                           let otherKey = dirtyKeys.first,
                           Int.random(in: 0..<100) < 40 {
                            let otherParts = otherKey.split(separator: ":", maxSplits: 1).map(String.init)
                            if otherParts.count == 2 {
                                _ = await engine.handleCommand(.startActionChannel(kind: .compareLineage, targetCategory: "\(parts[0]):\(parts[1])", targetId: "\(otherParts[0]):\(otherParts[1])"), from: id)
                            }
                        } else {
                            _ = await engine.handleCommand(.inspectEntityTraces(category: parts[0], entityId: parts[1]), from: id)
                        }
                    }
                }

                // 2. If bot holds an untorn LeverageCard (Polaroid!), blackmail (item or silence!) or ring bell!
                let myCards = snap.leverageCards.filter { $0.holderId == id && !$0.isTorn }
                if let card = myCards.first {
                    let alreadySent = snap.blackmailOffers.contains { $0.cardId == card.id }
                    if !alreadySent && Int.random(in: 0..<100) < 70 {
                        if Bool.random() {
                            _ = await engine.handleCommand(
                                .demandSilenceWithLeverage(cardId: card.id, demandText: "答应圆桌不投我，这张照片我立刻撕掉！"),
                                from: id
                            )
                        } else {
                            _ = await engine.handleCommand(
                                .demandWithLeverage(cardId: card.id, demandText: "交出你身上的东西，不然开会我就甩出你的照片！", demandItemTransfer: true),
                                from: id
                            )
                        }
                    } else if snap.currentAct != .act1Quiet && Int.random(in: 0..<100) < 18 {
                        _ = await engine.handleCommand(.ringBell, from: id)
                        decisionCooldown[id] = 2.0
                        continue
                    }
                }

                // 3. Killer bot dramatic plays: trigger blackout, wipe blood, plant dirty items, strike isolated guests!
                if p.isKiller {
                    if p.stains.contains(.bloodSleeve) && Int.random(in: 0..<100) < 42 {
                        _ = await engine.handleCommand(.wipeSelfBlood, from: id)
                    } else if !snap.isBlackout,
                              let fuse = scenario.map.fixtures.first(where: { $0.kind == "fusebox" }),
                              hypot(fuse.x - p.x, fuse.y - p.y) <= 84,
                              Int.random(in: 0..<100) < 38 {
                        _ = await engine.handleCommand(.togglePower(fixtureId: fuse.id), from: id)
                    } else if let nearDecal = snap.decals.first(where: { hypot($0.x - p.x, $0.y - p.y) < 70 }) {
                        _ = await engine.handleCommand(.wipeDecal(decalId: nearDecal.id), from: id)
                    } else if let target = snap.players.first(where: { $0.id != id && $0.status == .alive && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < 78 }) {
                        let nearbyOthers = snap.players.filter { $0.id != id && $0.id != target.id && $0.status == .alive && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < (snap.isBlackout ? 130 : 220) }.count
                        let strikeChance = snap.isBlackout ? 60 : 38
                        if nearbyOthers == 0 && Int.random(in: 0..<100) < strikeChance {
                            _ = await engine.handleCommand(.killPlayer(targetPlayerId: target.id), from: id)
                        } else if let carried = snap.items.first(where: { $0.location == .player(playerId: id) }), Int.random(in: 0..<100) < 28 {
                            _ = await engine.handleCommand(.startActionChannel(kind: .plantItem, targetCategory: carried.id, targetId: target.id), from: id)
                        }
                    }
                }

                // 3b. Opportunistic light forgery: bots carrying a clean non-weapon item sometimes smear fake blood!
                if Int.random(in: 0..<100) < 12,
                   let cleanItem = snap.items.first(where: {
                       $0.location == .player(playerId: id) && !$0.hasFakeBlood && !$0.tags.contains("murderWeapon") && !$0.tags.contains("bloody")
                   }) {
                    let overApplied = Int.random(in: 0..<100) < 30
                    _ = await engine.handleCommand(.startActionChannel(kind: .smearFakeBlood, targetCategory: overApplied ? "over" : "clean", targetId: cleanItem.id), from: id)
                }

                // 4. Pursue own secret victim-linked task using taskGuidance!
                if !p.objectiveCompleted, let g = snap.taskGuidance {
                    let distToGoal = hypot(g.targetX - p.x, g.targetY - p.y)
                    if distToGoal <= 96 {
                        if snap.activeTaskProgress?.isPausedByWitness == true {
                            // Someone walked in! Pretend to leave by picking another room center
                            _ = await engine.handleCommand(.cancelTask, from: id)
                            if let room = scenario.map.rooms.randomElement() {
                                let r = room.worldRect(tileSize: scenario.map.tileSize)
                                waypoints[id] = Point2D(x: (r.minX + r.maxX) * 0.5, y: (r.minY + r.maxY) * 0.5)
                            }
                        } else {
                            // Mash [F] to execute task!
                            _ = await engine.handleCommand(.startOrResumeTask, from: id)
                        }
                        decisionCooldown[id] = 0.45
                        continue
                    } else {
                        // Weighted Dijkstra doorway routing sharing locked-door penalties with SpatiotemporalEngine!
                        let lockedDoors = Set(snap.doors.filter(\.isLocked).map(\.id))
                        if p.roomId != g.targetRoomId,
                           let nextDoor = SpatiotemporalEngine.nextDoorToward(fromRoom: p.roomId, toRoom: g.targetRoomId, map: scenario.map, lockedDoorIds: lockedDoors) {
                            let isNextLocked = lockedDoors.contains(nextDoor.id)
                            let destRoomId = (nextDoor.roomA == p.roomId) ? nextDoor.roomB : nextDoor.roomA
                            let doorReach = hypot(p.x - nextDoor.x, p.y - nextDoor.y)
                            if isNextLocked && doorReach <= 54 {
                                // Don't blindly grind against a locked door; pick a temporary detour inside current room
                                if let curRoom = scenario.map.rooms.first(where: { $0.id == p.roomId }) {
                                    let rr = curRoom.worldRect(tileSize: scenario.map.tileSize)
                                    waypoints[id] = Point2D(
                                        x: Double.random(in: (rr.minX + 36)...(rr.maxX - 36)),
                                        y: Double.random(in: (rr.minY + 36)...(rr.maxY - 36))
                                    )
                                }
                            } else if let destRoom = scenario.map.rooms.first(where: { $0.id == destRoomId }) {
                                let rr = destRoom.worldRect(tileSize: scenario.map.tileSize)
                                let cx = (rr.minX + rr.maxX) * 0.5
                                let cy = (rr.minY + rr.maxY) * 0.5
                                // Stay inside the current room while approaching. The door seam sits in the wall gap.
                                let onCurrentSide = nextDoor.isHorizontal ? (p.y >= nextDoor.y ? 1.0 : -1.0) : (p.x >= nextDoor.x ? 1.0 : -1.0)
                                if doorReach > 70 {
                                    if nextDoor.isHorizontal {
                                        waypoints[id] = Point2D(x: nextDoor.x, y: nextDoor.y + onCurrentSide * 52)
                                    } else {
                                        waypoints[id] = Point2D(x: nextDoor.x + onCurrentSide * 52, y: nextDoor.y)
                                    }
                                } else if nextDoor.isHorizontal {
                                    let sign = (cy > nextDoor.y) ? 1.0 : -1.0
                                    waypoints[id] = Point2D(x: nextDoor.x, y: nextDoor.y + sign * 56)
                                } else {
                                    let sign = (cx > nextDoor.x) ? 1.0 : -1.0
                                    waypoints[id] = Point2D(x: nextDoor.x + sign * 52, y: nextDoor.y)
                                }
                            } else {
                                waypoints[id] = Point2D(x: nextDoor.x, y: nextDoor.y)
                            }
                        } else {
                            waypoints[id] = Point2D(x: g.targetX, y: g.targetY)
                        }
                    }
                } else if waypoints[id] == nil || hypot((waypoints[id]?.x ?? 0) - p.x, (waypoints[id]?.y ?? 0) - p.y) < 28 {
                    // After finishing main task, patrol toward higher-traffic rooms for social chaos!
                    if let nextRoom = scenario.map.rooms.randomElement() {
                        let r = nextRoom.worldRect(tileSize: scenario.map.tileSize)
                        waypoints[id] = Point2D(
                            x: Double.random(in: (r.minX + 42)...(r.maxX - 42)),
                            y: Double.random(in: (r.minY + 42)...(r.maxY - 42))
                        )
                    }
                }

                // 5. Opportunistic social drama: snap stained/panicking guests, propose alliances, report corpses!
                if let nearOther = snap.players.first(where: { $0.id != id && $0.status == .alive && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < 120 }) {
                    let hasSuspiciousTell = nearOther.isPanicking || !nearOther.stains.isEmpty || nearOther.visibleAct != nil
                    if hasSuspiciousTell && p.focus >= 20 && Int.random(in: 0..<100) < 42 {
                        _ = await engine.handleCommand(.snapPhoto(targetPlayerId: nearOther.id), from: id)
                    } else if hypot(nearOther.x - p.x, nearOther.y - p.y) < 92 && Int.random(in: 0..<100) < (p.isKiller ? 18 : 14) {
                        _ = await engine.handleCommand(.proposePact(targetPlayerId: nearOther.id), from: id)
                    } else if hypot(nearOther.x - p.x, nearOther.y - p.y) < 110 && Int.random(in: 0..<100) < 10 {
                        let conditionKind = p.isKiller ? "doNotAccuse" : "voteFor"
                        let targetPick = candidatesPick(from: snap.players, excluding: [id, nearOther.id]) ?? nearOther.id
                        _ = await engine.handleCommand(.proposeContract(counterpartyId: nearOther.id, stakeItemId: nil, conditionKind: conditionKind, targetPlayerId: targetPick), from: id)
                    }
                }
                if let deadNear = snap.players.first(where: { $0.status == .dead && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < 120 }),
                   !p.isKiller, Int.random(in: 0..<100) < 30 {
                    _ = await engine.handleCommand(.ringBell, from: id)
                    _ = deadNear
                }

                decisionCooldown[id] = Double.random(in: 0.25...0.52)

            case .roundtable:
                guard p.status == .alive, let rt = snap.roundtable else {
                    decisionCooldown[id] = 2.0
                    continue
                }
                let candidates = snap.players.filter { $0.status == .alive && $0.id != id }
                let myAllies = Set(snap.secretPacts.filter { $0.status == "active" }.compactMap { pact -> String? in
                    if pact.proposerId == id { return pact.targetId }
                    if pact.targetId == id { return pact.proposerId }
                    return nil
                })
                let silencedTargets = Set(p.silencedAgainstPlayerIds)
                let votable = candidates.filter { !silencedTargets.contains($0.id) }

                // 1. Slam untorn Polaroid LeverageCards!
                if let card = snap.leverageCards.first(where: { $0.holderId == id && !$0.isTorn && !$0.isPresented }),
                   Int.random(in: 0..<100) < 80 {
                    _ = await engine.handleCommand(.presentLeverageCard(cardId: card.id, slogan: "看我抓拍到的铁证！"), from: id)
                }
                // 2. Shout OBJECTION if accused (or defending an ally)!
                if let againstMe = rt.presented.first(where: { $0.targetPlayerId == id && !$0.wasObjected }),
                   !rt.objectedByPlayers.contains(id), Int.random(in: 0..<100) < 75 {
                    _ = await engine.handleCommand(.objectEvidence(presentedId: againstMe.id, counterItemId: nil, slogan: "反对！我当时根本不在那儿！"), from: id)
                }
                // 2b. Dramatic roundtable reveals: test bloody evidence or rip Polaroid stickers!
                if let bloodEv = rt.presented.first(where: { $0.canTestBlood && $0.inspectionState == "none" && $0.presenterId != id }),
                   Int.random(in: 0..<100) < 42 {
                    _ = await engine.handleCommand(.inspectEvidence(presentedId: bloodEv.id), from: id)
                } else if let photoEv = rt.presented.first(where: { $0.isPolaroid && $0.canRipSticker && $0.inspectionState == "none" && $0.presenterId != id }),
                          Int.random(in: 0..<100) < 38 {
                    _ = await engine.handleCommand(.tearPolaroidSticker(presentedId: photoEv.id), from: id)
                }
                // 3. Detective bot uses search on highest-suspicion suspect!
                if p.isDetective, !rt.detectiveSearchUsed,
                   let topSuspect = candidates.max(by: { (rt.suspicionScores[$0.id] ?? 0) < (rt.suspicionScores[$1.id] ?? 0) }),
                   Int.random(in: 0..<100) < 70 {
                    _ = await engine.handleCommand(.detectiveSearch(targetPlayerId: topSuspect.id), from: id)
                }
                // 4. Present physical evidence targeting best-matching suspect via EvidenceRelations!
                let courtPeople = snap.players.map(CourtPerson.init(player:))
                if let ev = snap.items.first(where: { $0.location == .player(playerId: id) && ($0.tags.contains("bloody") || $0.tags.contains("buttonClue") || $0.tags.contains("incriminating")) }),
                   Int.random(in: 0..<100) < 55 {
                    let briefing = EvidenceRelations.briefing(item: ev, scenario: scenario, people: courtPeople)
                    let matchingTarget = briefing.strongPlayerIds.first { tid in candidates.contains(where: { $0.id == tid }) }
                    let target = matchingTarget ?? candidates.randomElement()?.id
                    if let target {
                        let shout = scenario.dialogues.roundtablePrompts.randomElement() ?? "看这个！"
                        _ = await engine.handleCommand(.presentEvidence(itemId: ev.id, targetPlayerId: target, slogan: shout), from: id)
                    }
                }
                // 4b. Respond to incoming contracts, attempt evidence-pair linking, & occasionally stake a credibility star in roundtable!
                if rt.presented.count >= 2 && Int.random(in: 0..<100) < 28 {
                    let evA = rt.presented[0]
                    if let evB = rt.presented.dropFirst().first(where: { $0.id != evA.id }) {
                        _ = await engine.handleCommand(.linkEvidencePair(presentedIdA: evA.id, presentedIdB: evB.id), from: id)
                    }
                }
                for contract in snap.contracts where contract.counterpartyId == id && contract.status == .proposed {
                    let accept = p.isKiller ? (Int.random(in: 0..<100) < 75) : (Int.random(in: 0..<100) < 60)
                    _ = await engine.handleCommand(.respondContract(contractId: contract.id, accept: accept), from: id)
                }
                if !candidates.isEmpty, Int.random(in: 0..<100) < 12,
                   let partner = candidates.randomElement(),
                   let third = candidates.first(where: { $0.id != partner.id }) ?? candidates.first {
                    let cKind = Bool.random() ? "doNotObject" : "voteFor"
                    _ = await engine.handleCommand(.proposeContract(counterpartyId: partner.id, stakeItemId: nil, conditionKind: cKind, targetPlayerId: third.id), from: id)
                }
                // 4c. Relay observed signals through InformationDiffusionEngine (killers spin, innocents relay faithfully)
                if p.focus >= 20,
                   let signal = snap.diffusedSignals.first(where: { !$0.chain.contains(id) && $0.hopCount < InformationDiffusionEngine.maxHops }),
                   Int.random(in: 0..<100) < 22 {
                    let intent: DiffusionIntent = p.isKiller ? .spin : .faithful
                    let overrideRoom: String? = p.isKiller ? scenario.map.rooms.first(where: { $0.id != signal.roomId })?.id : nil
                    _ = await engine.handleCommand(.relaySignal(signalId: signal.id, intent: intent, overrideRoomId: overrideRoom), from: id)
                }
                // 5. Strategic vote driven by persistent BeliefStateEngine (killers frame momentum; innocents weigh direct evidence & trust)
                if rt.votes[id] == nil {
                    let botBelief = beliefs[id] ?? ActorBeliefState()
                    let votableIds = votable.map(\.id)
                    let pick = BeliefStateEngine.pickVoteTarget(
                        isKiller: p.isKiller,
                        candidates: votableIds,
                        belief: botBelief,
                        publicSuspicion: rt.suspicionScores,
                        allies: myAllies
                    )
                    let nonAlly = votable.filter { !myAllies.contains($0.id) }
                    let pool = nonAlly.isEmpty ? votable : nonAlly
                    let choice: String
                    if let tId = pick.targetId, pick.confidence >= 0.34 {
                        if myAllies.contains(tId) && !(p.isKiller || pick.confidence >= 0.65 || p.bonusObjective?.kind == .betrayAlly) {
                            choice = pool.randomElement()?.id ?? "skip"
                        } else {
                            choice = tId
                        }
                    } else if let randomNonAlly = pool.randomElement(), Int.random(in: 0..<100) < 62 {
                        choice = randomNonAlly.id
                    } else {
                        choice = "skip"
                    }
                    _ = await engine.handleCommand(.castVote(targetPlayerId: choice), from: id)
                }
                decisionCooldown[id] = Double.random(in: 0.9...2.0)

            case .lobby, .replaySummary:
                decisionCooldown[id] = 1.0
            }
        }
    }

    private func candidatesPick(from players: [PlayerView], excluding excluded: Set<String>) -> String? {
        players.first(where: { $0.status == .alive && !excluded.contains($0.id) })?.id
    }
}
