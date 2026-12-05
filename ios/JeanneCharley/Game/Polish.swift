import SwiftUI
import UIKit
import CoreMotion
import AVFoundation
import Combine

// Bounded decoded-image cache. The asset catalog remains the source of truth.
final class ArtStore {
    static let shared = ArtStore()
    private let cache = NSCache<NSString, UIImage>()
    private let queue = DispatchQueue(label: "novel.art.preload", qos: .utility)
    private var observer: NSObjectProtocol?
    private init() {
        cache.countLimit = 12
        cache.totalCostLimit = 48 * 1024 * 1024
        observer = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { [weak self] _ in
            self?.cache.removeAllObjects()
        }
    }
    func image(_ name: String) -> UIImage {
        let key = name as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let source = UIImage(named: name) else { return UIImage() }
        let decoded = source.preparingForDisplay() ?? source
        let cost = (decoded.cgImage.map { $0.bytesPerRow * $0.height }) ?? Int(decoded.size.width * decoded.size.height * decoded.scale * decoded.scale * 4)
        cache.setObject(decoded, forKey: key, cost: cost)
        return decoded
    }
    func prefetch(_ names: [String]) {
        let next = Array(Set(names)).sorted().prefix(6)
        queue.async { [weak self] in
            guard let self = self else { return }
            for name in next { _ = self.image(name) }
        }
    }
}

struct CachedArt: View {
    let name: String
    var body: some View { Image(uiImage: ArtStore.shared.image(name)).resizable() }
}

enum SceneMood: String {
    case menu, calm, warm, cold, tense, memory
    static func forScene(_ scene: StoryScene?) -> SceneMood {
        guard let s = scene else { return .menu }
        let a = s.art.lowercased()
        if ["double", "haunt", "panic", "clash", "surge", "shadow", "mirror", "blackout", "collision", "army"].contains(where: { a.contains($0) }) { return .tense }
        if ["hug", "kiss", "cocoa", "holiday_talk", "common_room"].contains(where: { a.contains($0) }) { return .warm }
        if a.contains("snow") || s.location.hasPrefix("Двор") || a.contains("courtyard") || a.contains("roof") { return .cold }
        if s.text.localizedCaseInsensitiveContains("воспоминан") || s.text.localizedCaseInsensitiveContains("вспомнила") { return .memory }
        return .calm
    }
    var dramatic: Bool { self == .tense }
    var tint: Color {
        switch self {
        case .tense: return Color(red: 0.58, green: 0.015, blue: 0.055)
        case .warm: return Color(red: 0.9, green: 0.42, blue: 0.18)
        case .cold: return Color(red: 0.25, green: 0.48, blue: 0.8)
        default: return .clear
        }
    }
}

final class MenuTilt: ObservableObject {
    @Published var offset = CGSize.zero
    private let manager = CMMotionManager()
    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 20
        manager.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let g = data?.gravity else { return }
            let x = max(-5.0, min(5.0, g.y * 6))
            let y = max(-4.0, min(4.0, g.x * 5))
            self?.offset = CGSize(width: x, height: y)
        }
    }
    func stop() { manager.stopDeviceMotionUpdates(); offset = .zero }
    deinit { manager.stopDeviceMotionUpdates() }
}

struct AtmosphericParticles: View {
    let mood: SceneMood
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { tick in
            Canvas { ctx, size in
                let t = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 180)
                let snow = mood == .cold
                let ember = mood == .tense
                let count = snow ? 26 : 15
                for i in 0..<count {
                    let k = Double(i)
                    let x = ((k * 0.6180339).truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)
                    let travel = (k * 0.173 + t * (snow ? 0.035 : 0.012)).truncatingRemainder(dividingBy: 1)
                    let px = CGFloat(x) * size.width + CGFloat(sin(t * 0.65 + k * 2.0)) * 13
                    let py = CGFloat(ember ? 1 - travel : travel) * size.height
                    let r = CGFloat(0.7 + Double(i % 4) * 0.32)
                    let color: Color = ember ? .orange.opacity(0.26) : .white.opacity(snow ? 0.34 : 0.13)
                    ctx.fill(Path(ellipseIn: CGRect(x: px, y: py, width: r * 2, height: r * 2)), with: .color(color))
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct GentleShake: GeometryEffect {
    var pulse: CGFloat
    var animatableData: CGFloat { get { pulse } set { pulse = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let wave = sin(pulse * .pi * 4) * 3 * max(0, 1 - pulse)
        return ProjectionTransform(CGAffineTransform(translationX: wave, y: 0))
    }
}

struct PolishedBackdrop: View {
    let name: String
    let mood: SceneMood
    let isMenu: Bool
    let animated: Bool
    let camera: Bool
    let particles: Bool
    let lighting: Bool
    let horror: Bool
    let parallax: Bool
    let vignette: Bool
    @State private var drift = false
    @State private var pulse: CGFloat = 0
    @StateObject private var tilt = MenuTilt()
    private var shouldDrift: Bool { animated && camera && !isMenu }
    private var shouldTilt: Bool { animated && parallax && isMenu }
    var body: some View {
        GeometryReader { g in
            ZStack {
                CachedArt(name: name).scaledToFill().frame(width: g.size.width, height: g.size.height).clipped().blur(radius: 22).opacity(isMenu ? 0.35 : 0.5)
                CachedArt(name: name).scaledToFit()
                    .frame(width: g.size.width, height: g.size.height, alignment: isMenu ? .trailing : .top)
                    .scaleEffect(shouldDrift && drift ? 1.024 : 1)
                    .offset(shouldTilt ? tilt.offset : .zero)
                    .saturation(lighting && mood == .memory ? 0.72 : 1)
                    .clipped()
                if lighting { mood.tint.opacity(mood == .tense ? 0.075 : 0.045).blendMode(.softLight) }
                if vignette {
                    RadialGradient(colors: [.clear, .black.opacity(0.05), .black.opacity(0.33)], center: .center, startRadius: g.size.height * 0.18, endRadius: max(g.size.width, g.size.height) * 0.58)
                }
                if isMenu {
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.93), location: 0.22), .init(color: Color(red: 0.20, green: 0.025, blue: 0.045).opacity(0.55), location: 0.43), .init(color: .clear, location: 0.68)], startPoint: .leading, endPoint: .trailing)
                } else {
                    LinearGradient(stops: [.init(color: .black.opacity(0.22), location: 0), .init(color: .clear, location: 0.18), .init(color: .clear, location: 0.68), .init(color: .black.opacity(0.45), location: 1)], startPoint: .top, endPoint: .bottom)
                }
                if animated && particles { AtmosphericParticles(mood: mood) }
            }
            .frame(width: g.size.width, height: g.size.height).clipped()
            .modifier(GentleShake(pulse: pulse))
        }
        .ignoresSafeArea()
        .onAppear { configureMotion() }
        .onChange(of: shouldDrift) { _ in configureMotion() }
        .onChange(of: shouldTilt) { _ in configureMotion() }
        .onDisappear { tilt.stop() }
        .task(id: name) {
            pulse = 0
            if animated && horror && mood.dramatic && !isMenu {
                try? await Task.sleep(nanoseconds: 120_000_000)
                if !Task.isCancelled { withAnimation(.easeOut(duration: 0.4)) { pulse = 1 } }
            }
        }
    }
    private func configureMotion() {
        withAnimation(nil) { drift = false }
        if shouldDrift { withAnimation(.easeInOut(duration: 12).repeatForever(autoreverses: true)) { drift = true } }
        if shouldTilt { tilt.start() } else { tilt.stop() }
    }
}

enum NovelAudioCue: String { case tap, choice, bell, wind, steps, door, tension, ending }

/// Original offline synthesized audio. No external files or streaming.
final class NovelSound: ObservableObject {
    private var ambient: AVAudioPlayer?
    private var effects: [AVAudioPlayer] = []
    private var buffers: [String: Data] = [:]
    private var activeMood: SceneMood?
    private let rate = 22050
    func music(_ mood: SceneMood, volume: Double, enabled: Bool) {
        guard enabled && volume > 0 else { ambient?.stop(); ambient = nil; activeMood = nil; return }
        if activeMood == mood, let current = ambient, current.isPlaying {
            current.volume = Float(volume); return
        }
        ambient?.stop()
        ambient = nil
        activeMood = nil
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        let key = "music-" + mood.rawValue
        let data: Data
        if let cached = buffers[key] { data = cached } else {
            data = makeMusic(mood); buffers[key] = data
        }
        guard let p = try? AVAudioPlayer(data: data) else { return }
        p.numberOfLoops = -1; p.volume = Float(volume); p.prepareToPlay(); p.play()
        ambient = p; activeMood = mood
    }
    func play(_ cue: NovelAudioCue, volume: Double, enabled: Bool) {
        guard enabled && volume > 0 else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        effects.removeAll { !$0.isPlaying }
        if effects.count >= 4 { effects.removeFirst().stop() }
        let key = "fx-" + cue.rawValue
        let data: Data
        if let cached = buffers[key] { data = cached } else { data = makeEffect(cue); buffers[key] = data }
        if let p = try? AVAudioPlayer(data: data) {
            p.volume = Float(volume); p.prepareToPlay(); p.play(); effects.append(p)
        }
    }
    func stop() {
        ambient?.stop(); ambient = nil; activeMood = nil
        effects.forEach { $0.stop() }; effects.removeAll()
    }
    private func makeMusic(_ mood: SceneMood) -> Data {
        // Integer harmonics over an eight-second loop prevent discontinuities.
        let roots: [Double]
        switch mood {
        case .tense: roots = [55, 58.25, 82.5, 110]
        case .warm: roots = [65.5, 82.5, 98, 131]
        case .cold: roots = [55, 65.5, 82.5, 110]
        case .memory: roots = [49, 65.5, 73.5, 98]
        default: roots = [49, 58.25, 73.5, 98]
        }
        return wave(seconds: 8) { t, _ in
            var value = 0.0
            for (i, root) in roots.enumerated() {
                let f = (root * 8).rounded() / 8
                let swell = 0.56 + 0.34 * sin(2 * .pi * t / 8 + Double(i) * 1.8)
                value += sin(2 * .pi * f * t) * swell * (i == 0 ? 0.095 : 0.032)
                value += sin(2 * .pi * f * 2 * t) * 0.008
            }
            let glimmer = sin(2 * .pi * roots[0] * 8 * t) * pow(max(0, sin(2 * .pi * t / 4)), 5) * 0.022
            return value + glimmer
        }
    }
    private func makeEffect(_ cue: NovelAudioCue) -> Data {
        let duration: Double
        switch cue { case .tap: duration = 0.09; case .choice: duration = 0.18; case .bell: duration = 1.4; case .wind: duration = 1.1; case .steps: duration = 0.45; case .door: duration = 0.8; case .tension: duration = 0.75; case .ending: duration = 1.5 }
        return wave(seconds: duration) { t, noise in
            let tail = max(0, 1 - t / duration)
            let attack = min(1, t / 0.018)
            let envelope = attack * tail * tail
            switch cue {
            case .tap: return envelope * (sin(2 * .pi * 690 * t) * 0.22 + noise * 0.045)
            case .choice: return envelope * (sin(2 * .pi * (490 * t + 620 * t * t)) * 0.23 + sin(2 * .pi * 780 * t) * 0.06)
            case .bell: return envelope * (sin(2 * .pi * 784 * t) * 0.22 + sin(2 * .pi * 1177 * t) * 0.12 + sin(2 * .pi * 2050 * t) * 0.04)
            case .wind: return envelope * (noise * 0.075 + sin(2 * .pi * 92 * t) * 0.05) * (0.55 + 0.45 * sin(t * 12))
            case .steps: return envelope * (noise * 0.13 + sin(2 * .pi * 75 * t) * 0.16) * pow(abs(sin(t * 17)), 8)
            case .door: return envelope * (sin(2 * .pi * (150 * t - 55 * t * t)) * 0.15 + noise * 0.12)
            case .tension: return envelope * (sin(2 * .pi * 53 * t) * 0.25 + sin(2 * .pi * 57 * t) * 0.14 + noise * 0.055)
            case .ending: return envelope * (sin(2 * .pi * 261.625 * t) * 0.12 + sin(2 * .pi * 329.625 * t) * 0.09 + sin(2 * .pi * 392 * t) * 0.065)
            }
        }
    }
    private func wave(seconds: Double, sample: (Double, Double) -> Double) -> Data {
        let frames = Int(seconds * Double(rate))
        var bytes = Data()
        bytes.reserveCapacity(frames * 2 + 44)
        func ascii(_ s: String) { bytes.append(contentsOf: s.utf8) }
        func u16(_ n: UInt16) { var v = n.littleEndian; withUnsafeBytes(of: &v) { bytes.append(contentsOf: $0) } }
        func u32(_ n: UInt32) { var v = n.littleEndian; withUnsafeBytes(of: &v) { bytes.append(contentsOf: $0) } }
        ascii("RIFF"); u32(UInt32(36 + frames * 2)); ascii("WAVE"); ascii("fmt "); u32(16); u16(1); u16(1)
        u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16); ascii("data"); u32(UInt32(frames * 2))
        var seed: UInt32 = 1234567
        var filtered = 0.0
        for i in 0..<frames {
            seed = seed &* 1664525 &+ 1013904223
            filtered = 0.78 * filtered + 0.22 * (Double(seed) / Double(UInt32.max) * 2 - 1)
            let value = max(-1, min(1, sample(Double(i) / Double(rate), filtered)))
            u16(UInt16(bitPattern: Int16(value * 32760)))
        }
        return bytes
    }
}

struct CompactMenuButton: View {
    let title: String
    let symbol: String
    let height: CGFloat
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 19)
                Text(title).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .font(.system(size: max(11, min(16, height * 0.45)), weight: .medium, design: .serif))
            .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.72))
            .padding(.horizontal, 12).frame(height: height)
            .background(LinearGradient(colors: [Color(red: 0.25, green: 0.04, blue: 0.07), Color(red: 0.11, green: 0.016, blue: 0.026)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(red: 0.75, green: 0.28, blue: 0.28).opacity(0.9), lineWidth: 0.8))
            .contentShape(Rectangle())
        }.buttonStyle(CompactPress())
    }
}
struct CompactPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.975 : 1).opacity(configuration.isPressed ? 0.78 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
struct GallerySelection: Identifiable {
    let id: String
    let title: String
}
