import AppKit
import GameCore

/// Renders a shareable 1928 vintage yellowed front-page newspaper PNG from a match's ReplayLog.
public enum NewspaperGenerator {
    public static func renderFrontPage(
        replay: ReplayLog,
        scenario: ScenarioPack,
        logoImage: NSImage? = nil
    ) -> NSImage {
        let width: CGFloat = 960
        let height: CGFloat = 1280
        let img = NSImage(size: NSSize(width: width, height: height))

        img.lockFocus()
        defer { img.unlockFocus() }
        guard let ctx = NSGraphicsContext.current?.cgContext else { return img }

        // Aged parchment background
        let bgColor = NSColor(calibratedRed: 0.94, green: 0.89, blue: 0.76, alpha: 1.0)
        bgColor.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()

        // Subtle vintage vignette/aged paper border
        let borderDark = NSColor(calibratedRed: 0.22, green: 0.16, blue: 0.10, alpha: 1.0)
        let inkMuted = NSColor(calibratedRed: 0.36, green: 0.28, blue: 0.20, alpha: 1.0)
        let crimsonInk = NSColor(calibratedRed: 0.62, green: 0.12, blue: 0.10, alpha: 1.0)
        let greenInk = NSColor(calibratedRed: 0.14, green: 0.42, blue: 0.22, alpha: 1.0)

        borderDark.setStroke()
        let outer = NSBezierPath(rect: NSRect(x: 24, y: 24, width: width - 48, height: height - 48))
        outer.lineWidth = 4
        outer.stroke()
        let inner = NSBezierPath(rect: NSRect(x: 34, y: 34, width: width - 68, height: height - 68))
        inner.lineWidth = 1.5
        inner.stroke()

        // Helper for drawing wrapped attributed text from top-down y coordinate
        func drawText(_ text: String, x: CGFloat, topY: CGFloat, w: CGFloat, h: CGFloat, font: NSFont, color: NSColor, align: NSTextAlignment = .left) {
            let style = NSMutableParagraphStyle()
            style.alignment = align
            style.lineBreakMode = .byWordWrapping
            style.lineSpacing = 3
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: style
            ]
            let nsRect = NSRect(x: x, y: height - topY - h, width: w, height: h)
            (text as NSString).draw(in: nsRect, withAttributes: attrs)
        }

        func drawRule(topY: CGFloat, x1: CGFloat = 56, x2: CGFloat = width - 56, thickness: CGFloat = 2) {
            borderDark.setStroke()
            let p = NSBezierPath()
            p.move(to: NSPoint(x: x1, y: height - topY))
            p.line(to: NSPoint(x: x2, y: height - topY))
            p.lineWidth = thickness
            p.stroke()
        }

        // Masthead
        let modBadge = replay.nightModifier == .classic ? "雨夜原味" : "\(replay.nightModifier.icon) \(replay.nightModifier.title)"
        drawText("号外特刊 · \(replay.paceMode.displayName) · \(modBadge)", x: 56, topY: 54, w: 420, h: 24, font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .bold), color: inkMuted)
        drawText("《凶手查案》官方剪报 · 售价 2 铜板", x: width - 356, topY: 54, w: 300, h: 24, font: NSFont.monospacedSystemFont(ofSize: 13, weight: .bold), color: inkMuted, align: .right)
        drawRule(topY: 82, thickness: 2)

        if let logo = logoImage {
            logo.draw(in: NSRect(x: 60, y: height - 166, width: 72, height: 72))
        }
        drawText("\(replay.scenarioTitle) · 晚报", x: 140, topY: 96, w: width - 280, h: 64, font: NSFont.systemFont(ofSize: 42, weight: .black), color: borderDark, align: .center)
        drawRule(topY: 174, thickness: 4)
        drawRule(topY: 181, thickness: 1)

        // Sensational auto-generated headline
        let headline = buildHeadline(replay: replay)
        drawText(headline, x: 56, topY: 196, w: width - 112, h: 108, font: NSFont.systemFont(ofSize: 32, weight: .black), color: crimsonInk, align: .center)
        drawRule(topY: 314, thickness: 2)

        // Deck / Ending summary
        drawText("【本报快讯】\(replay.ending.title)：\(replay.ending.description)", x: 60, topY: 328, w: width - 120, h: 64, font: NSFont.systemFont(ofSize: 15, weight: .semibold), color: borderDark)
        drawRule(topY: 400, thickness: 1.5)

        // Two-column layout divider
        let midX = width * 0.52
        ctx.saveGState()
        borderDark.setStroke()
        let vLine = NSBezierPath()
        vLine.move(to: NSPoint(x: midX, y: height - 412))
        vLine.line(to: NSPoint(x: midX, y: height - 920))
        vLine.lineWidth = 1.5
        vLine.stroke()
        ctx.restoreGState()

        // LEFT COLUMN: Dawn Police Dual-Track Reckoning
        drawText("🚔 天亮警方双线清算名单", x: 56, topY: 418, w: midX - 80, h: 30, font: NSFont.systemFont(ofSize: 20, weight: .black), color: borderDark)
        var leftY: CGFloat = 458
        for rec in replay.policeCharges.prefix(6) {
            let boxColor = rec.arrested ? crimsonInk : greenInk
            let boxRect = NSRect(x: 56, y: height - leftY - 68, width: midX - 76, height: 68)
            boxColor.withAlphaComponent(0.08).setFill()
            NSBezierPath(roundedRect: boxRect, xRadius: 4, yRadius: 4).fill()
            boxColor.setStroke()
            let strokePath = NSBezierPath(roundedRect: boxRect, xRadius: 4, yRadius: 4)
            strokePath.lineWidth = 1
            strokePath.stroke()

            drawText("\(rec.playerName)（\(rec.roleName)）— \(rec.verdictTitle) · \(rec.personalScore)分", x: 66, topY: leftY + 8, w: midX - 96, h: 22, font: NSFont.systemFont(ofSize: 12.5, weight: .bold), color: boxColor)
            let reason = rec.charges.prefix(2).joined(separator: "；")
            drawText(reason, x: 66, topY: leftY + 32, w: midX - 96, h: 34, font: NSFont.systemFont(ofSize: 11.5, weight: .regular), color: inkMuted)
            leftY += 76
        }

        // RIGHT COLUMN: Title Awards + Highlight Timeline
        let rx = midX + 20
        let rw = width - 56 - rx
        drawText("🏆 本期荒诞人物榜", x: rx, topY: 418, w: rw, h: 30, font: NSFont.systemFont(ofSize: 20, weight: .black), color: borderDark)
        var rightY: CGFloat = 458
        if replay.titles.isEmpty {
            drawText("今晚宾客们意外地收敛，无人获得奇葩称号。", x: rx, topY: rightY, w: rw, h: 36, font: NSFont.systemFont(ofSize: 13, weight: .regular), color: inkMuted)
            rightY += 42
        } else {
            for award in replay.titles.prefix(4) {
                drawText("「\(award.title)」\(award.playerName)", x: rx, topY: rightY, w: rw, h: 22, font: NSFont.systemFont(ofSize: 14, weight: .bold), color: crimsonInk)
                drawText(award.description, x: rx, topY: rightY + 20, w: rw, h: 22, font: NSFont.systemFont(ofSize: 11.5, weight: .regular), color: inkMuted)
                rightY += 48
            }
        }

        drawRule(topY: max(680, rightY + 12), x1: rx, x2: width - 56, thickness: 1)
        let hlTop = max(694, rightY + 26)
        drawText("⏱ 案发现场离谱实录", x: rx, topY: hlTop, w: rw, h: 28, font: NSFont.systemFont(ofSize: 18, weight: .black), color: borderDark)
        var hy = hlTop + 34
        for h in replay.highlights.prefix(6) {
            let mm = Int(h.t) / 60
            let ss = Int(h.t) % 60
            let line = String(format: "[%02d:%02d] %@", mm, ss, h.text)
            drawText(line, x: rx, topY: hy, w: rw, h: 34, font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium), color: borderDark)
            hy += 34
        }

        // Bottom Stamp
        drawRule(topY: 940, thickness: 2)
        drawText("本案共耗时 \(Int(replay.durationSec)) 秒 · 全员秘密任务真相档案", x: 56, topY: 956, w: width - 112, h: 26, font: NSFont.systemFont(ofSize: 15, weight: .black), color: borderDark, align: .center)

        var by: CGFloat = 992
        for (i, entry) in replay.revealedObjectives.prefix(6).enumerated() {
            let col: CGFloat = (i % 2 == 0) ? 56 : (width * 0.5 + 10)
            let row = CGFloat(i / 2)
            let y = by + row * 56
            let mark = entry.completed ? "✓ 已掩盖" : "✗ 未完成"
            drawText("• \(entry.playerName)：\(entry.taskTitle)（\(mark)）", x: col, topY: y, w: width * 0.44, h: 22, font: NSFont.systemFont(ofSize: 12.5, weight: .bold), color: borderDark)
            drawText("  背锅原因：\(entry.looksSuspiciousBecause)", x: col, topY: y + 20, w: width * 0.44, h: 20, font: NSFont.systemFont(ofSize: 11, weight: .regular), color: inkMuted)
        }
        by += 176

        // Red official stamp circle
        let stampRect = NSRect(x: width - 210, y: height - 1220, width: 136, height: 136)
        crimsonInk.withAlphaComponent(0.75).setStroke()
        let stamp = NSBezierPath(ovalIn: stampRect)
        stamp.lineWidth = 4
        stamp.stroke()
        drawText("警方结案\n归档专印", x: width - 196, topY: 1124, w: 108, h: 64, font: NSFont.systemFont(ofSize: 20, weight: .black), color: crimsonInk.withAlphaComponent(0.78), align: .center)

        drawText("《凶手查案》· 欢迎截图转发给你的开黑损友", x: 56, topY: 1208, w: width - 112, h: 24, font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold), color: inkMuted, align: .center)

        return img
    }

    public static func savePNGToDesktop(image: NSImage, scenarioId: String) throws -> URL {
        let png = try encodePNG(image)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let stamp = formatter.string(from: Date())
        let desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        let url = desktop.appendingPathComponent("凶手查案_头版号外_\(stamp).png")
        try png.write(to: url)
        GameLogger.shared.info("NEWSPAPER", "已导出复古报纸头版至: \(url.path)")
        return url
    }

    public static func savePNGToArchive(image: NSImage, matchId: String) throws -> URL {
        let png = try encodePNG(image)
        let dir = PlayerArchiveStore.newspapersDirectoryURL()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeId = matchId.replacingOccurrences(of: "/", with: "_")
        let url = dir.appendingPathComponent("newspaper_\(safeId).png")
        try png.write(to: url, options: .atomic)
        return url
    }

    private static func encodePNG(_ image: NSImage) throws -> Data {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "NewspaperGenerator", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法生成 PNG 图像数据"])
        }
        return png
    }

    private static func buildHeadline(replay: ReplayLog) -> String {
        let killerSlain = replay.policeCharges.contains { $0.isKiller && $0.verdictTitle.contains("黑吃黑") }
        let betrayed = replay.betrayalCount > 0 || replay.titles.contains { $0.id == "betrayal_master" }
        let clown = replay.titles.contains { $0.id == "friendly_fire" }
        let arrestedCount = replay.policeCharges.filter(\.arrested).count

        if killerSlain {
            return "惊！\(replay.scenarioTitle)黑吃黑！\n真凶竟遭宾客当场手刃！"
        } else if betrayed {
            return "塑料同盟当场反目背刺 \(max(1, replay.betrayalCount)) 次！\n\(arrestedCount)名宾客清晨齐刷刷戴铐！"
        } else if clown {
            return "侦探搜身翻车沦为小丑！\n\(replay.scenarioTitle)陷入离奇罗生门！"
        } else if arrestedCount >= 4 {
            return "全员恶人！警方破门惊呆：\n一屋子\(arrestedCount)人竟无一个清白！"
        }
        return "离奇惨案告破：\(replay.ending.title)！\n真相竟比小说更加荒诞！"
    }
}
