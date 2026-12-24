import Foundation
import AVFoundation
import GameCore

public enum GameSFX: String, Sendable {
    case footstep
    case taskComplete
    case witnessPause
    case shutterLeverage
    case thunder
    case bell
    case deskSlam
    case objection
    case badgeShatter
    case killImpact
    case betrayalSting
    case buttonRip
    case click
    case squirtSyrup
    case tapeRip
    case reagentFizz
    case ghostBoo
    case paperWhoosh
    case doorRattle
}

/// Zero-dependency procedural retro-atmospheric sound engine powered by AVAudioEngine.
@MainActor
public final class SoundManager: ObservableObject {
    public static let shared = SoundManager()

    @Published public var isEnabled: Bool = true {
        didSet {
            if isEnabled {
                startAmbientRainIfNeeded()
            } else {
                stopAmbientRain()
            }
            GameLogger.shared.info("AUDIO", "游戏音效开关: \(isEnabled ? "开" : "关")")
        }
    }

    private var engine: AVAudioEngine?
    private var rainNode: AVAudioPlayerNode?
    private var sfxNode: AVAudioPlayerNode?
    private var isStarted = false
    private var isRainPlaying = false
    private let sampleRate: Double = 22_050
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    private var bufferCache: [GameSFX: AVAudioPCMBuffer] = [:]
    private var rainBuffer: AVAudioPCMBuffer?
    private var lastFootstepTime: TimeInterval = 0

    private init() {}

    public func toggleEnabled() {
        isEnabled.toggle()
    }

    public func startAmbientRainIfNeeded() {
        guard isEnabled else { return }
        ensureEngine()
        guard let rainNode, isStarted, !isRainPlaying else { return }
        if rainBuffer == nil {
            rainBuffer = generateRainBuffer(durationSec: 4.0)
        }
        guard let buf = rainBuffer else { return }
        rainNode.volume = 0.14
        rainNode.scheduleBuffer(buf, at: nil, options: .loops, completionHandler: nil)
        rainNode.play()
        isRainPlaying = true
        GameLogger.shared.info("AUDIO", "雨夜环境白噪音已启动")
    }

    public func stopAmbientRain() {
        rainNode?.stop()
        isRainPlaying = false
    }

    public func playFootstep() {
        let now = CACurrentMediaTime()
        guard now - lastFootstepTime >= 0.24 else { return }
        lastFootstepTime = now
        play(.footstep, volume: 0.22)
    }

    public func play(_ sfx: GameSFX, volume: Float = 0.65) {
        guard isEnabled else { return }
        ensureEngine()
        guard let sfxNode, isStarted else { return }
        let buf: AVAudioPCMBuffer
        if let cached = bufferCache[sfx] {
            buf = cached
        } else {
            buf = synthesize(sfx)
            bufferCache[sfx] = buf
        }
        sfxNode.volume = volume
        sfxNode.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        if !sfxNode.isPlaying {
            sfxNode.play()
        }
    }

    private func ensureEngine() {
        if isStarted { return }
        let eng = AVAudioEngine()
        let rain = AVAudioPlayerNode()
        let sfx = AVAudioPlayerNode()
        eng.attach(rain)
        eng.attach(sfx)
        eng.connect(rain, to: eng.mainMixerNode, format: format)
        eng.connect(sfx, to: eng.mainMixerNode, format: format)
        eng.prepare()
        do {
            try eng.start()
            self.engine = eng
            self.rainNode = rain
            self.sfxNode = sfx
            self.isStarted = true
            GameLogger.shared.info("AUDIO", "SoundManager AVAudioEngine 初始化成功")
        } catch {
            GameLogger.shared.warn("AUDIO", "SoundManager 启动失败（可能无输出设备）: \(error.localizedDescription)")
        }
    }

    // MARK: - Procedural Waveform Synthesis

    private func makeBuffer(durationSec: Double, fill: (Int, Double) -> Float) -> AVAudioPCMBuffer {
        let count = max(64, Int(durationSec * sampleRate))
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
        buf.frameLength = AVAudioFrameCount(count)
        let ch = buf.floatChannelData![0]
        for i in 0..<count {
            let t = Double(i) / sampleRate
            ch[i] = max(-0.98, min(0.98, fill(i, t)))
        }
        return buf
    }

    private func generateRainBuffer(durationSec: Double) -> AVAudioPCMBuffer {
        var b0: Float = 0
        var b1: Float = 0
        return makeBuffer(durationSec: durationSec) { _, _ in
            let white = Float.random(in: -1...1)
            // Soft low-pass pink-ish rain noise
            b0 = 0.88 * b0 + 0.12 * white
            b1 = 0.96 * b1 + 0.04 * b0
            return (b0 * 0.45 + b1 * 0.55) * 0.65
        }
    }

    private func synthesize(_ sfx: GameSFX) -> AVAudioPCMBuffer {
        switch sfx {
        case .footstep:
            return makeBuffer(durationSec: 0.07) { _, t in
                let env = Float(exp(-t * 58))
                let thump = Float(sin(2 * .pi * 115 * t))
                let grit = Float.random(in: -0.35...0.35) * Float(exp(-t * 95))
                return (thump * 0.55 + grit) * env * 0.7
            }

        case .taskComplete:
            return makeBuffer(durationSec: 0.42) { _, t in
                let freq = t < 0.16 ? 523.25 : 659.25 // C5 -> E5
                let env = Float(exp(-(t < 0.16 ? t : (t - 0.16)) * 9))
                return Float(sin(2 * .pi * freq * t)) * env * 0.45
            }

        case .witnessPause:
            // Tense double heartbeat "Lub-Dub!"
            return makeBuffer(durationSec: 0.48) { _, t in
                let beat1 = Float(exp(-t * 22)) * Float(sin(2 * .pi * 62 * t))
                let t2 = t - 0.18
                let beat2 = t2 >= 0 ? Float(exp(-t2 * 26)) * Float(sin(2 * .pi * 54 * t2)) : 0
                return (beat1 + beat2 * 0.85) * 0.95
            }

        case .shutterLeverage:
            return makeBuffer(durationSec: 0.14) { _, t in
                let env = Float(exp(-t * 48))
                return (Float.random(in: -1...1) * 0.7 + Float(sin(2 * .pi * 920 * t)) * 0.3) * env * 0.55
            }

        case .thunder:
            var lp: Float = 0
            return makeBuffer(durationSec: 1.65) { _, t in
                let env = Float(exp(-t * 1.9)) * Float(min(1.0, t * 14))
                let white = Float.random(in: -1...1)
                lp = 0.93 * lp + 0.07 * white
                let rumble = Float(sin(2 * .pi * 46 * t)) * 0.25
                return (lp * 1.8 + rumble) * env * 0.85
            }

        case .bell:
            return makeBuffer(durationSec: 0.95) { _, t in
                let env = Float(exp(-t * 4.2))
                let f1 = Float(sin(2 * .pi * 880 * t))
                let f2 = Float(sin(2 * .pi * 1760 * t)) * 0.45
                let f3 = Float(sin(2 * .pi * 2420 * t)) * 0.25
                return (f1 + f2 + f3) * env * 0.4
            }

        case .deskSlam:
            return makeBuffer(durationSec: 0.24) { _, t in
                let env = Float(exp(-t * 24))
                let boom = Float(sin(2 * .pi * (140 - t * 320) * t))
                let slap = Float.random(in: -0.6...0.6) * Float(exp(-t * 60))
                return (boom * 0.85 + slap) * env * 0.95
            }

        case .objection:
            // Dramatic rising chord sting!
            return makeBuffer(durationSec: 0.52) { _, t in
                let env = Float(exp(-t * 4.5))
                let f1 = Float(sin(2 * .pi * 440 * t))
                let f2 = Float(sin(2 * .pi * 659.25 * t))
                let f3 = Float(sin(2 * .pi * 880 * t))
                let punch = Float(sin(2 * .pi * 110 * t)) * Float(exp(-t * 18))
                return ((f1 + f2 + f3) * 0.22 + punch * 0.55) * env * 0.9
            }

        case .badgeShatter:
            // Metallic shatter + comical descending slide
            return makeBuffer(durationSec: 0.72) { _, t in
                if t < 0.28 {
                    let env = Float(exp(-t * 16))
                    let tink = Float(sin(2 * .pi * 2600 * t)) + Float(sin(2 * .pi * 3400 * t))
                    let noise = Float.random(in: -1...1)
                    return (tink * 0.25 + noise * 0.45) * env * 0.65
                } else {
                    let dt = t - 0.28
                    let freq = max(140, 420 - dt * 520)
                    let env = Float(exp(-dt * 4.5))
                    return Float(sin(2 * .pi * freq * dt)) * env * 0.48
                }
            }

        case .killImpact:
            return makeBuffer(durationSec: 0.40) { _, t in
                let env = Float(exp(-t * 11))
                let slash = Float.random(in: -1...1) * Float(exp(-t * 30)) * 0.55
                let drop = Float(sin(2 * .pi * (160 - t * 240) * t)) * 0.75
                return (slash + drop) * env * 0.9
            }

        case .betrayalSting:
            return makeBuffer(durationSec: 0.65) { _, t in
                let env = Float(exp(-t * 3.8))
                let c1 = Float(sin(2 * .pi * 311.13 * t)) // Eb4
                let c2 = Float(sin(2 * .pi * 329.63 * t)) // E4 (dissonant tension!)
                let c3 = Float(sin(2 * .pi * 155.56 * t))
                return (c1 + c2 + c3) * 0.25 * env
            }

        case .buttonRip:
            return makeBuffer(durationSec: 0.16) { _, t in
                let env = Float(exp(-t * 34))
                return (Float.random(in: -1...1) * 0.8 + Float(sin(2 * .pi * 1400 * t)) * 0.2) * env * 0.55
            }

        case .click:
            return makeBuffer(durationSec: 0.04) { _, t in
                let env = Float(exp(-t * 95))
                return Float(sin(2 * .pi * 680 * t)) * env * 0.35
            }

        case .squirtSyrup:
            // Goofy bubbly pop + squishy low sweep
            return makeBuffer(durationSec: 0.28) { _, t in
                let env = Float(exp(-t * 14))
                let freq = 240 + 420 * sin(t * 28)
                let bubble = Float(sin(2 * .pi * freq * t)) * 0.65
                let hiss = Float.random(in: -0.4...0.4) * Float(exp(-t * 24))
                return (bubble + hiss) * env * 0.8
            }

        case .tapeRip:
            // Crisp ripping noise burst!
            return makeBuffer(durationSec: 0.30) { _, t in
                let env = Float(exp(-t * 8.5)) * (t < 0.02 ? Float(t / 0.02) : 1.0)
                let rasp = Float(sin(2 * .pi * (1200 + t * 900) * t)) * 0.25
                let tear = Float.random(in: -1...1) * 0.75
                return (tear + rasp) * env * 0.65
            }

        case .reagentFizz:
            // Sparkling high-frequency fizz for blood test
            return makeBuffer(durationSec: 0.55) { _, t in
                let env = Float(sin(.pi * min(1.0, t / 0.55)))
                let fizz = Float.random(in: -0.8...0.8) * (Float(sin(2 * .pi * 18 * t)) * 0.5 + 0.5)
                let chime = Float(sin(2 * .pi * 1320 * t)) * 0.16 * Float(exp(-t * 5))
                return (fizz * 0.55 + chime) * env * 0.6
            }

        case .ghostBoo:
            // Spooky playful descending ghost wail + thump
            return makeBuffer(durationSec: 0.62) { _, t in
                let env = Float(exp(-t * 4.2)) * Float(min(1.0, t * 20))
                let freq = 540 - t * 380 + sin(t * 32) * 35
                let wail = Float(sin(2 * .pi * freq * t)) * 0.62
                let boo = Float(sin(2 * .pi * 92 * t)) * Float(exp(-t * 16)) * 0.55
                return (wail + boo) * env * 0.85
            }

        case .paperWhoosh:
            // Airy fluttering toss sound
            return makeBuffer(durationSec: 0.26) { _, t in
                let env = Float(sin(.pi * min(1.0, t / 0.26)))
                let swoosh = Float.random(in: -0.7...0.7) * Float(sin(2 * .pi * 4 * t) * 0.4 + 0.6)
                return swoosh * env * 0.55
            }

        case .doorRattle:
            // Double wooden knock / handle tug rattle
            return makeBuffer(durationSec: 0.22) { _, t in
                let k1 = Float(exp(-t * 36)) * Float(sin(2 * .pi * 145 * t))
                let t2 = t - 0.10
                let k2 = t2 >= 0 ? Float(exp(-t2 * 40)) * Float(sin(2 * .pi * 132 * t2)) : 0
                let click = Float.random(in: -0.45...0.45) * Float(exp(-t * 75))
                return (k1 + k2 * 0.9 + click) * 0.85
            }
        }
    }
}
