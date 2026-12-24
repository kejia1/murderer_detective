import AppKit
import SpriteKit
import GameCore

public enum PortraitExpression: Sendable {
    case normal
    case sweating
    case smirk
    case clown
}

public enum PixelArtFactory {
    public static func color(hex: String, alpha: CGFloat = 1.0) -> NSColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        return NSColor(calibratedRed: r, green: g, blue: b, alpha: alpha)
    }

    public static func makePixelTexture(width: Int, height: Int, draw: (CGContext) -> Void) -> SKTexture {
        let cs = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: bitmapInfo
        ) else {
            return SKTexture()
        }
        ctx.setAllowsAntialiasing(false)
        ctx.setShouldAntialias(false)
        draw(ctx)
        guard let cg = ctx.makeImage() else { return SKTexture() }
        let tex = SKTexture(cgImage: cg)
        tex.filteringMode = .nearest
        return tex
    }

    public static func makePixelPortraitImage(
        role: RoleDef,
        expression: PortraitExpression,
        isDetective: Bool,
        size: Int = 96
    ) -> NSImage {
        let grid = 16
        let cell = size / grid
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            img.unlockFocus()
            return img
        }
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)

        func px(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ hex: String) {
            ctx.setFillColor(color(hex: hex).cgColor)
            ctx.fill(CGRect(x: x * cell, y: (grid - y - h) * cell, width: w * cell, height: h * cell))
        }

        // Background
        px(0, 0, 16, 16, "#1E222B")
        px(1, 1, 14, 14, "#2A2F3B")

        // Shoulders / Coat
        px(2, 11, 12, 5, role.colorHex)
        px(5, 11, 6, 5, role.accentHex)
        px(6, 11, 4, 2, "#E8D5C4")

        // Head
        px(4, 4, 8, 7, "#E8CBB4")
        px(4, 3, 8, 2, "#2A1F1A") // hair top
        px(3, 4, 1, 4, "#2A1F1A")
        px(12, 4, 1, 4, "#2A1F1A")

        // Hat accent
        px(3, 2, 10, 1, role.accentHex)
        px(4, 1, 8, 1, role.colorHex)

        // Eyes
        if expression == .sweating {
            px(5, 7, 2, 1, "#111111")
            px(9, 7, 2, 1, "#111111")
            px(6, 6, 1, 1, "#FFFFFF")
            px(10, 6, 1, 1, "#FFFFFF")
            // Blue sweat drops!
            px(12, 5, 1, 2, "#4FC3F7")
            px(13, 7, 1, 2, "#4FC3F7")
        } else if expression == .smirk {
            px(5, 7, 2, 1, "#111111")
            px(9, 7, 2, 1, "#111111")
            px(5, 6, 2, 1, "#2A1F1A")
            px(9, 6, 2, 1, "#2A1F1A")
        } else {
            px(6, 7, 1, 1, "#111111")
            px(9, 7, 1, 1, "#111111")
        }

        // Mouth
        switch expression {
        case .normal:
            px(6, 9, 4, 1, "#7B4E3C")
        case .sweating:
            px(6, 9, 4, 1, "#1B1B1B")
            px(7, 10, 2, 1, "#1B1B1B")
        case .smirk:
            px(6, 9, 3, 1, "#7B4E3C")
            px(9, 8, 1, 1, "#7B4E3C")
        case .clown:
            px(6, 9, 4, 1, "#7B4E3C")
            // Big Red Clown Nose!
            px(7, 7, 2, 2, "#FF2E2E")
            px(7, 7, 1, 1, "#FF9E9E")
        }

        // Detective badge in corner
        if isDetective {
            px(12, 12, 3, 3, "#E5B94E")
            px(13, 13, 1, 1, "#FFF4C2")
        }

        img.unlockFocus()
        return img
    }

    /// Renders a visual vintage Polaroid snapshot showing the caught suspect's pixel sprite at the scene.
    public static func makePolaroidImage(
        role: RoleDef?,
        stains: [VisualStain],
        roomName: String,
        clockText: String,
        suspiciousAct: String
    ) -> NSImage {
        let w: CGFloat = 152
        let h: CGFloat = 176
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        defer { img.unlockFocus() }

        // Creamy Polaroid frame
        NSColor(calibratedRed: 0.95, green: 0.93, blue: 0.88, alpha: 1.0).setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: w, height: h), xRadius: 5, yRadius: 5).fill()

        // Dark photo window
        let photoRect = NSRect(x: 10, y: 42, width: w - 20, height: h - 52)
        NSColor(calibratedRed: 0.09, green: 0.11, blue: 0.16, alpha: 1.0).setFill()
        photoRect.fill()

        // Subtle warm spotlight cone inside photo
        NSColor(calibratedRed: 0.98, green: 0.82, blue: 0.42, alpha: 0.18).setFill()
        NSBezierPath(ovalIn: NSRect(x: 34, y: 54, width: 84, height: 96)).fill()

        // Draw crisp pixel suspect sprite inside the photo!
        if let role {
            let tex = makeCharacterTexture(role: role, stains: stains, isDetective: false)
            let cg = tex.cgImage()
            if let ctx = NSGraphicsContext.current?.cgContext {
                ctx.saveGState()
                ctx.interpolationQuality = .none
                ctx.draw(cg, in: CGRect(x: 52, y: 62, width: 48, height: 72))
                ctx.restoreGState()
            }
        }

        // Red "REC / EVIDENCE" corner tag
        NSColor(calibratedRed: 0.85, green: 0.15, blue: 0.15, alpha: 0.92).setFill()
        NSBezierPath(roundedRect: NSRect(x: 14, y: h - 28, width: 42, height: 14), xRadius: 2, yRadius: 2).fill()
        let recAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 8.5, weight: .black),
            .foregroundColor: NSColor.white
        ]
        ("REC ●" as NSString).draw(at: NSPoint(x: 18, y: h - 26), withAttributes: recAttrs)

        // Handwritten-style Polaroid bottom caption
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .bold),
            .foregroundColor: NSColor(calibratedRed: 0.15, green: 0.12, blue: 0.10, alpha: 1.0)
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 0.62, green: 0.14, blue: 0.12, alpha: 1.0)
        ]
        ("\(clockText) \(roomName)" as NSString).draw(at: NSPoint(x: 10, y: 24), withAttributes: titleAttrs)
        let clipped = suspiciousAct.count > 13 ? String(suspiciousAct.prefix(13)) + "…" : suspiciousAct
        (clipped as NSString).draw(at: NSPoint(x: 10, y: 8), withAttributes: subAttrs)

        return img
    }

    public static func makeCharacterTexture(role: RoleDef, stains: [VisualStain], isDetective: Bool) -> SKTexture {
        return makePixelTexture(width: 16, height: 24) { ctx in
            func px(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ hex: String) {
                ctx.setFillColor(color(hex: hex).cgColor)
                ctx.fill(CGRect(x: x, y: y, width: w, height: h))
            }

            // Shoes (bottom y=0..2)
            px(4, 0, 3, 2, "#1A1412")
            px(9, 0, 3, 2, "#1A1412")

            // Legs
            px(5, 2, 2, 4, "#23252E")
            px(9, 2, 2, 4, "#23252E")

            // Coat / Body
            px(3, 6, 10, 8, role.colorHex)
            px(6, 7, 4, 6, role.accentHex)

            // Arms
            px(2, 7, 1, 6, role.colorHex)
            px(13, 7, 1, 6, role.colorHex)

            // Head
            px(4, 14, 8, 6, "#E8CBB4")
            // Eyes
            px(6, 16, 1, 2, "#141414")
            px(9, 16, 1, 2, "#141414")
            // Hair & Hat
            px(3, 20, 10, 2, role.accentHex)
            px(4, 22, 8, 2, "#2A1F1A")

            // Visual Stains — deliberately bright contrasting pixel tells!
            if stains.contains(.bloodSleeve) {
                px(2, 7, 2, 2, "#D61A1A")
                px(13, 8, 1, 2, "#FF2A2A")
            }
            if stains.contains(.whitePowder) {
                px(4, 5, 2, 2, "#F2FFF2")
                px(10, 4, 2, 1, "#FFFFFF")
            }
            if stains.contains(.wineSplash) {
                px(6, 8, 2, 2, "#8E1630")
                px(9, 6, 1, 2, "#B71C46")
            }
            if stains.contains(.sootSmoke) {
                px(5, 19, 2, 1, "#2A2A2A")
                px(10, 18, 2, 1, "#3A3A3A")
            }
            if stains.contains(.clownNose) {
                px(7, 15, 2, 2, "#FF2222")
            }
            if stains.contains(.syrupHand) {
                // Bright sticky pink fake-blood syrup on both hands!
                px(2, 6, 2, 2, "#FF5C8D")
                px(12, 6, 2, 2, "#FF5C8D")
            }
            if stains.contains(.inkSmudge) {
                // Sloppy dark sticker-ink smudge on cheek!
                px(4, 15, 2, 1, "#1C2541")
                px(10, 14, 1, 2, "#2B3A67")
            }

            // Copper Detective Badge on chest
            if isDetective {
                px(10, 11, 2, 2, "#FFD54F")
            }
        }
    }

    public static func makeCorpseTexture() -> SKTexture {
        return makePixelTexture(width: 28, height: 14) { ctx in
            func px(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ hex: String) {
                ctx.setFillColor(color(hex: hex).cgColor)
                ctx.fill(CGRect(x: x, y: y, width: w, height: h))
            }
            // Blood halo
            px(1, 1, 26, 12, "#6E0F0F")
            px(4, 3, 20, 8, "#8F1414")
            // Lying figure
            px(6, 4, 14, 6, "#2E2930")
            px(2, 5, 4, 4, "#D6B7A0")
            px(10, 6, 2, 3, "#E5EEF8") // silver letter opener sticking out!
            px(11, 8, 1, 2, "#FF3B3B")
        }
    }

    public static func makeItemTexture(colorHex: String, kind: String) -> SKTexture {
        return makePixelTexture(width: 12, height: 12) { ctx in
            func px(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ hex: String) {
                ctx.setFillColor(color(hex: hex).cgColor)
                ctx.fill(CGRect(x: x, y: y, width: w, height: h))
            }
            px(1, 1, 10, 10, "#111111")
            switch kind {
            case "weapon":
                px(2, 2, 2, 2, "#6D4C41")
                px(4, 4, 6, 6, colorHex)
                px(8, 8, 2, 2, "#FF2E2E")
            case "valuables":
                px(4, 2, 4, 8, colorHex)
                px(2, 4, 8, 4, colorHex)
                px(5, 6, 2, 2, "#FFFFFF")
            case "document":
                px(3, 2, 6, 8, colorHex)
                px(4, 7, 4, 1, "#5D4037")
                px(4, 5, 3, 1, "#5D4037")
            default:
                px(3, 3, 6, 6, colorHex)
                px(4, 7, 2, 2, "#FFFFFF")
            }
        }
    }
}
