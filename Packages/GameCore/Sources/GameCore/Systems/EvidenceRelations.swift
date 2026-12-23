import Foundation

/// A person as seen at the roundtable: nickname plus the character they are playing.
public struct CourtPerson: Sendable, Equatable {
    public let id: String
    public let displayName: String
    public let roleId: String
    public let shoeType: ShoeType
    public let stains: Set<VisualStain>

    public init(id: String, displayName: String, roleId: String, shoeType: ShoeType, stains: Set<VisualStain>) {
        self.id = id
        self.displayName = displayName
        self.roleId = roleId
        self.shoeType = shoeType
        self.stains = stains
    }

    public init(player: PlayerView) {
        self.init(
            id: player.id,
            displayName: player.displayName,
            roleId: player.roleId,
            shoeType: player.shoeType,
            stains: Set(player.stains)
        )
    }

    public init(player: PlayerState) {
        self.init(
            id: player.id,
            displayName: player.displayName,
            roleId: player.roleId,
            shoeType: player.shoeType,
            stains: player.stains
        )
    }
}

/// One readable reason an item points at a person. Strength 3 is the item's owner, 2 is a physical trace, 1 is only a shared shoe print.
public struct EvidenceLink: Sendable, Equatable, Identifiable {
    public let playerId: String
    public let playerLabel: String
    public let strength: Int
    public let reason: String

    public var id: String { playerId + "|" + reason }

    public init(playerId: String, playerLabel: String, strength: Int, reason: String) {
        self.playerId = playerId
        self.playerLabel = playerLabel
        self.strength = strength
        self.reason = reason
    }
}

public struct EvidenceBriefing: Sendable, Equatable {
    public let headline: String
    public let links: [EvidenceLink]

    public var strongPlayerIds: [String] {
        var seen: [String] = []
        for link in links where link.strength >= 2 && !seen.contains(link.playerId) {
            seen.append(link.playerId)
        }
        return seen
    }

    public func bestStrength(for playerId: String) -> Int {
        links.filter { $0.playerId == playerId }.map(\.strength).max() ?? 0
    }
}

public enum EvidenceRelations {
    public static func briefing(item: EvidenceItem, scenario: ScenarioPack, people: [CourtPerson]) -> EvidenceBriefing {
        let links = makeLinks(item: item, scenario: scenario, people: people)
        return EvidenceBriefing(headline: makeHeadline(item: item, links: links), links: links)
    }

    /// How hard an accusation should land. A slam that names the wrong person barely moves suspicion.
    public static func suspicionDelta(bestStrength: Int, tags: Set<String>) -> Int {
        switch bestStrength {
        case 3...:
            return (tags.contains("murderWeapon") || tags.contains("bloody")) ? 42 : 34
        case 2:
            return 30
        case 1:
            return 14
        default:
            return 6
        }
    }

    public static func accusationFit(itemName: String, targetLabel: String?, bestStrength: Int, strongLabels: [String]) -> String {
        guard let targetLabel else {
            return "没有点名。要咬住人，先在席上选中上面写到的那个人。"
        }
        switch bestStrength {
        case 3...:
            return "指控咬住了 \(targetLabel)。【\(itemName)】就是冲着这个人来的。"
        case 2:
            return "指控咬住了现场痕迹：\(targetLabel) 和【\(itemName)】对得上。"
        case 1:
            return "只咬住了一点鞋印。\(targetLabel) 和别人撞款，不够定案。"
        default:
            if strongLabels.isEmpty {
                return "【\(itemName)】目前指不出具体的人，拿去指控 \(targetLabel) 几乎不加嫌疑。"
            }
            return "指控对不上。\(targetLabel) 和【\(itemName)】没关系，真正咬住的是\(strongLabels.joined(separator: "、"))。"
        }
    }

    private static func makeLinks(item: EvidenceItem, scenario: ScenarioPack, people: [CourtPerson]) -> [EvidenceLink] {
        var links: [EvidenceLink] = []
        var owners = Set<String>()

        if let ownerRoleId = item.trueOwnerId,
           let role = scenario.meta.roles.first(where: { $0.id == ownerRoleId }),
           let person = people.first(where: { $0.roleId == ownerRoleId }) {
            owners.insert(person.id)
            links.append(EvidenceLink(
                playerId: person.id,
                playerLabel: label(person, scenario: scenario),
                strength: 3,
                reason: "这是\(role.title)\(role.name)的东西。\(role.motive)"
            ))
        }

        if case .player(let holderId) = item.location,
           let holder = people.first(where: { $0.id == holderId }),
           !owners.contains(holderId) {
            links.append(EvidenceLink(
                playerId: holder.id,
                playerLabel: label(holder, scenario: scenario),
                strength: 2,
                reason: "此刻在这个人身上。若不是原主，就是刚偷到，或被人塞进来栽赃。"
            ))
        }

        if let touchedId = item.lastTouchedBy,
           let touched = people.first(where: { $0.id == touchedId }),
           !owners.contains(touchedId),
           item.location != .player(playerId: touchedId) {
            links.append(EvidenceLink(
                playerId: touched.id,
                playerLabel: label(touched, scenario: scenario),
                strength: 2,
                reason: "最后亲手碰过这件东西的是这个人。"
            ))
        }

        let stainClues: [(String, VisualStain, String)] = [
            ("powder", .whitePowder, "瓶壁上的白粉"),
            ("wineStain", .wineSplash, "瓶口的红酒渍"),
            ("bloody", .bloodSleeve, "上面的血迹"),
            ("murderWeapon", .bloodSleeve, "凶器上的血")
        ]
        var usedStain = Set<String>()
        for person in people {
            for (tag, stain, because) in stainClues where item.tags.contains(tag) && person.stains.contains(stain) {
                let key = person.id + "|" + stain.rawValue
                guard usedStain.insert(key).inserted else { continue }
                links.append(EvidenceLink(
                    playerId: person.id,
                    playerLabel: label(person, scenario: scenario),
                    strength: 2,
                    reason: "身上有\(stain.displayName)，对得上\(because)。"
                ))
            }
            if item.location == .destroyed, item.tags.contains("flammable"), person.stains.contains(.sootSmoke) {
                links.append(EvidenceLink(
                    playerId: person.id,
                    playerLabel: label(person, scenario: scenario),
                    strength: 2,
                    reason: "满身烟灰，像是刚把这件东西烧过。"
                ))
            }
        }

        if item.tags.contains("murderWeapon") {
            let printShoes = scenario.meta.initialDecals
                .filter { $0.kind == "footprint" && $0.shoeType != .none }
                .map(\.shoeType)
            if let shoe = printShoes.first {
                for person in people where person.shoeType == shoe && !links.contains(where: { $0.playerId == person.id && $0.strength >= 2 }) {
                    links.append(EvidenceLink(
                        playerId: person.id,
                        playerLabel: label(person, scenario: scenario),
                        strength: 1,
                        reason: "案发现场血脚印是\(shoe.displayName)，这个人也穿\(shoe.displayName)。同款的人不止一个。"
                    ))
                }
            }
        }

        return links
    }

    private static func makeHeadline(item: EvidenceItem, links: [EvidenceLink]) -> String {
        guard let top = links.map(\.strength).max() else {
            return "【\(item.name)】\(item.description) 眼下对不上任何一个在场的人。"
        }
        let topLinks = uniquePeople(links.filter { $0.strength == top })
        if top >= 3, let owner = topLinks.first {
            var text = "【\(item.name)】指向 \(owner.playerLabel)。\(owner.reason)"
            let extras = uniquePeople(links.filter { $0.playerId != owner.playerId && $0.strength >= 2 })
            if !extras.isEmpty {
                let extraText = extras.prefix(2).map { "\($0.playerLabel)：\($0.reason)" }.joined(separator: " ")
                text += " 另外对得上 \(extraText)"
            }
            return text
        }
        if top >= 2 {
            let bits = topLinks.prefix(3).map { "\($0.playerLabel)（\($0.reason)）" }.joined(separator: "；")
            return "【\(item.name)】没有写名字，但现场对得上：\(bits)"
        }
        let names = topLinks.map(\.playerLabel).joined(separator: "、")
        return "【\(item.name)】只能缩小范围，对得上的人有：\(names)。同一种鞋印不能单凭这一条定罪。"
    }

    private static func uniquePeople(_ links: [EvidenceLink]) -> [EvidenceLink] {
        var seen = Set<String>()
        return links.filter { seen.insert($0.playerId).inserted }
    }

    public static func label(_ person: CourtPerson, scenario: ScenarioPack) -> String {
        let nick = person.displayName.replacingOccurrences(of: "[AI] ", with: "")
        if let role = scenario.meta.roles.first(where: { $0.id == person.roleId }) {
            return "\(nick) 饰 \(role.name)（\(role.title)）"
        }
        return nick
    }
}
