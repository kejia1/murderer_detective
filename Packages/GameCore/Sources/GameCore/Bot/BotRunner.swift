import Foundation

/// Human-like AI runner: bots pursue their secret victim-linked tasks, blackmail witnesses,
/// respond to pacts/offers, rip buttons on death, slam Polaroid photos & Shout OBJECTION in roundtable!
public struct BotRunner: Sendable {
    private var waypoints: [String: Point2D] = [:]
    private var decisionCooldown: [String: Double] = [:]

    public init() {}

    public mutating func step(engine: MatchEngine, dt: Double) async {
        let ids = await engine.allPlayerIDs()
        let scenario = await engine.currentScenario()

        for id in ids {
            let phase = await engine.currentPhase()
            guard let p = await engine.playerState(id: id), p.isBot else { continue }
            decisionCooldown[id, default: 0] -= dt

            // Immediate 2.5s Last-Breath reaction when killed!
            let snap = await engine.snapshot(for: id)
            if let lb = snap.lastBreath, !lb.triggered {
                if Int.random(in: 0..<100) < 60 {
                    _ = await engine.handleCommand(.struggleLastBreath, from: id)
                }
                continue
            }

            if decisionCooldown[id, default: 0] > 0 {
                // Smoothly walk toward active waypoint during freeRoam
                if phase == .freeRoam, p.status == .alive, let target = waypoints[id] {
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
                    if let f = scenario.map.fixtures.randomElement(), Int.random(in: 0..<100) < 35 {
                        _ = await engine.handleCommand(.ghostHaunt(fixtureId: f.id), from: id)
                    }
                    decisionCooldown[id] = Double.random(in: 4.5...8.0)
                    continue
                }

                // 1. Respond to pending BlackmailOffers & SecretPacts!
                for offer in snap.blackmailOffers where offer.toPlayerId == id && offer.status == "pending" {
                    let accept = Int.random(in: 0..<100) < 55
                    _ = await engine.handleCommand(.respondBlackmailOffer(offerId: offer.id, accept: accept), from: id)
                }
                for pact in snap.secretPacts where pact.targetId == id && pact.status == "pending" {
                    let accept = Int.random(in: 0..<100) < 65
                    _ = await engine.handleCommand(.respondPact(pactId: pact.id, accept: accept), from: id)
                }

                // 2. If bot holds an untorn LeverageCard (Polaroid!), blackmail or ring bell!
                let myCards = snap.leverageCards.filter { $0.holderId == id && !$0.isTorn }
                if let card = myCards.first {
                    let alreadySent = snap.blackmailOffers.contains { $0.cardId == card.id }
                    if !alreadySent && Int.random(in: 0..<100) < 65 {
                        _ = await engine.handleCommand(
                            .demandWithLeverage(cardId: card.id, demandText: "交出你身上的东西，不然开会我就甩出你的照片！", demandItemTransfer: true),
                            from: id
                        )
                    } else if Int.random(in: 0..<100) < 16 {
                        _ = await engine.handleCommand(.ringBell, from: id)
                        decisionCooldown[id] = 2.0
                        continue
                    }
                }

                // 3. Killer bot opportunistic plays: wipe blood, plant items, kill isolated target!
                if p.isKiller {
                    if p.stains.contains(.bloodSleeve) && Int.random(in: 0..<100) < 40 {
                        _ = await engine.handleCommand(.wipeSelfBlood, from: id)
                    } else if let nearDecal = snap.decals.first(where: { hypot($0.x - p.x, $0.y - p.y) < 70 }) {
                        _ = await engine.handleCommand(.wipeDecal(decalId: nearDecal.id), from: id)
                    } else if let target = snap.players.first(where: { $0.id != id && $0.status == .alive && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < 76 }) {
                        let nearbyOthers = snap.players.filter { $0.id != id && $0.id != target.id && $0.status == .alive && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < 220 }.count
                        if nearbyOthers == 0 && Int.random(in: 0..<100) < 35 {
                            _ = await engine.handleCommand(.killPlayer(targetPlayerId: target.id), from: id)
                        } else if let carried = snap.items.first(where: { $0.location == .player(playerId: id) }), Int.random(in: 0..<100) < 20 {
                            _ = await engine.handleCommand(.plantItemOnPlayer(itemId: carried.id, targetPlayerId: target.id), from: id)
                        }
                    }
                }

                // 4. Pursue own secret victim-linked task using taskGuidance!
                if !p.objectiveCompleted, let g = snap.taskGuidance {
                    let distToGoal = hypot(g.targetX - p.x, g.targetY - p.y)
                    if distToGoal <= 96 {
                        if snap.activeTaskProgress?.isPausedByWitness == true {
                            // Someone walked in! Pretend to leave by picking a random corridor point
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
                        // Clean BFS doorway routing across rooms so bots never snag on walls!
                        if p.roomId != g.targetRoomId,
                           let nextDoor = nextDoorToward(fromRoom: p.roomId, toRoom: g.targetRoomId, map: scenario.map) {
                            let destRoomId = (nextDoor.roomA == p.roomId) ? nextDoor.roomB : nextDoor.roomA
                            if let destRoom = scenario.map.rooms.first(where: { $0.id == destRoomId }) {
                                let rr = destRoom.worldRect(tileSize: scenario.map.tileSize)
                                let cx = (rr.minX + rr.maxX) * 0.5
                                let cy = (rr.minY + rr.maxY) * 0.5
                                if hypot(p.x - nextDoor.x, p.y - nextDoor.y) > 22 {
                                    waypoints[id] = Point2D(x: nextDoor.x, y: nextDoor.y)
                                } else if nextDoor.isHorizontal {
                                    let sign = (cy > nextDoor.y) ? 1.0 : -1.0
                                    waypoints[id] = Point2D(x: nextDoor.x, y: nextDoor.y + sign * 48)
                                } else {
                                    let sign = (cx > nextDoor.x) ? 1.0 : -1.0
                                    waypoints[id] = Point2D(x: nextDoor.x + sign * 48, y: nextDoor.y)
                                }
                            } else {
                                waypoints[id] = Point2D(x: nextDoor.x, y: nextDoor.y)
                            }
                        } else {
                            waypoints[id] = Point2D(x: g.targetX, y: g.targetY)
                        }
                    }
                } else if waypoints[id] == nil || hypot((waypoints[id]?.x ?? 0) - p.x, (waypoints[id]?.y ?? 0) - p.y) < 28 {
                    if let nextRoom = scenario.map.rooms.randomElement() {
                        let r = nextRoom.worldRect(tileSize: scenario.map.tileSize)
                        waypoints[id] = Point2D(
                            x: Double.random(in: (r.minX + 42)...(r.maxX - 42)),
                            y: Double.random(in: (r.minY + 42)...(r.maxY - 42))
                        )
                    }
                }

                // 5. Opportunistic social interactions: snap photo, propose pact, pickup clues, report corpses
                if let nearOther = snap.players.first(where: { $0.id != id && $0.status == .alive && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < 92 }) {
                    if Int.random(in: 0..<100) < 10 {
                        _ = await engine.handleCommand(.proposePact(targetPlayerId: nearOther.id), from: id)
                    } else if nearOther.isPanicking && Int.random(in: 0..<100) < 35 {
                        _ = await engine.handleCommand(.snapPhoto(targetPlayerId: nearOther.id), from: id)
                    }
                }
                if let deadNear = snap.players.first(where: { $0.status == .dead && $0.x > 0 && hypot($0.x - p.x, $0.y - p.y) < 120 }),
                   !p.isKiller, Int.random(in: 0..<100) < 24 {
                    _ = await engine.handleCommand(.ringBell, from: id)
                    _ = deadNear
                }

                decisionCooldown[id] = Double.random(in: 0.25...0.55)

            case .roundtable:
                guard p.status == .alive, let rt = snap.roundtable else {
                    decisionCooldown[id] = 2.0
                    continue
                }
                let candidates = snap.players.filter { $0.status == .alive && $0.id != id }

                // 1. Slam untorn Polaroid LeverageCards!
                if let card = snap.leverageCards.first(where: { $0.holderId == id && !$0.isTorn && !$0.isPresented }),
                   Int.random(in: 0..<100) < 75 {
                    _ = await engine.handleCommand(.presentLeverageCard(cardId: card.id, slogan: "看我抓拍到的铁证！"), from: id)
                }
                // 2. Shout OBJECTION if accused!
                if let againstMe = rt.presented.first(where: { $0.targetPlayerId == id && !$0.wasObjected }),
                   !rt.objectedByPlayers.contains(id), Int.random(in: 0..<100) < 70 {
                    _ = await engine.handleCommand(.objectEvidence(presentedId: againstMe.id, counterItemId: nil, slogan: "反对！我当时根本不在那儿！"), from: id)
                }
                // 3. Detective bot uses search on highest-suspicion suspect!
                if p.isDetective, !rt.detectiveSearchUsed,
                   let topSuspect = candidates.max(by: { (rt.suspicionScores[$0.id] ?? 0) < (rt.suspicionScores[$1.id] ?? 0) }),
                   Int.random(in: 0..<100) < 65 {
                    _ = await engine.handleCommand(.detectiveSearch(targetPlayerId: topSuspect.id), from: id)
                }
                // 4. Present physical evidence
                if let ev = snap.items.first(where: { $0.location == .player(playerId: id) && ($0.tags.contains("bloody") || $0.tags.contains("buttonClue") || $0.tags.contains("incriminating")) }),
                   let suspect = candidates.randomElement(),
                   Int.random(in: 0..<100) < 42 {
                    let shout = scenario.dialogues.roundtablePrompts.randomElement() ?? "看这个！"
                    _ = await engine.handleCommand(.presentEvidence(itemId: ev.id, targetPlayerId: suspect.id, slogan: shout), from: id)
                }
                // 5. Smart vote weighted by suspicionScores (with occasional pact betrayal!)
                if rt.votes[id] == nil {
                    let topTarget = candidates.max { (rt.suspicionScores[$0.id] ?? 0) < (rt.suspicionScores[$1.id] ?? 0) }
                    let topScore = topTarget.flatMap { rt.suspicionScores[$0.id] } ?? 0
                    let choice: String
                    if topScore >= 30, let t = topTarget {
                        choice = t.id
                    } else if Int.random(in: 0..<100) < 30 {
                        choice = "skip"
                    } else {
                        choice = candidates.randomElement()?.id ?? "skip"
                    }
                    _ = await engine.handleCommand(.castVote(targetPlayerId: choice), from: id)
                }
                decisionCooldown[id] = Double.random(in: 1.0...2.2)

            case .lobby, .replaySummary:
                decisionCooldown[id] = 1.0
            }
        }
    }

    private func nextDoorToward(fromRoom: String, toRoom: String, map: MapDef) -> DoorDef? {
        guard fromRoom != toRoom else { return nil }
        var queue: [(room: String, firstDoor: DoorDef?)] = [(fromRoom, nil)]
        var visited = Set<String>([fromRoom])
        while !queue.isEmpty {
            let (cur, first) = queue.removeFirst()
            for door in map.doors where door.roomA == cur || door.roomB == cur {
                let next = (door.roomA == cur) ? door.roomB : door.roomA
                let stepDoor = first ?? door
                if next == toRoom { return stepDoor }
                if visited.insert(next).inserted {
                    queue.append((next, stepDoor))
                }
            }
        }
        return nil
    }
}
