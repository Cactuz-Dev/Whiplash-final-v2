import SwiftUI
import UniformTypeIdentifiers

// MARK: - Main screen

struct ContentView: View {
    @StateObject private var game = GameModel()
    @State private var touching = false
    @State private var showImporter = false
    @State private var effects: [SmackEffect] = []
    @State private var shakeCount: CGFloat = 0

    private let words = ["SMACK!", "WHAP!", "CRACK!", "TWACK!", "BAM!"]

    var body: some View {
        GeometryReader { geo in
            let drumSize = min(geo.size.width * 0.72, geo.size.height * 0.26)
            let cardH = geo.size.height * 0.17
            let cardW = min(geo.size.width - 40, cardH * 1.8)

            ZStack {
                stageBackground.ignoresSafeArea()

                // Catches taps anywhere on the screen
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named("stage"))
                            .onChanged { value in
                                if !touching {
                                    touching = true
                                    spawnSmack(at: value.location)
                                    game.handleTouch()
                                }
                            }
                            .onEnded { _ in touching = false }
                    )

                VStack(spacing: 8) {
                    // Everything here ignores touches so taps reach the drum area.
                    VStack(spacing: 8) {
                        VStack(spacing: 0) {
                            Text("NOT MY TEMPO")
                                .font(.system(size: 26, weight: .black, design: .serif))
                                .kerning(3)
                                .foregroundColor(.white)
                            Text(String(format: "7/4  •  ♩ = %.1f", game.targetBPM))
                                .font(.caption)
                                .foregroundColor(.orange)
                        }

                        fletcherCard(width: cardW, height: cardH)

                        VStack(spacing: 2) {
                            Text(game.message)
                                .font(.system(size: 28, weight: .heavy, design: .serif))
                                .multilineTextAlignment(.center)
                                .minimumScaleFactor(0.6)
                                .lineLimit(2)
                                .foregroundColor(messageColor)
                            Text(game.subtitle)
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                        .padding(.horizontal)

                        VStack(spacing: 4) {
                            TempoMeter(bpm: game.bpm,
                                       target: game.targetBPM,
                                       tolerance: game.tolerance)
                            HStack {
                                Text("DRAGGING")
                                Spacer()
                                Text("RUSHING")
                            }
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.gray)
                        }
                        .padding(.horizontal, 30)

                        if game.phase == .stopped || game.phase == .won {
                            Text("TAP THE DRUM TO TRY AGAIN")
                                .font(.system(size: 12, weight: .bold))
                                .kerning(2)
                                .foregroundColor(.orange)
                                .frame(height: 20)
                        } else {
                            BeatDots(beat: game.beat)
                        }

                        DrumView(size: drumSize, hit: touching)
                            .frame(height: drumSize + 10)

                        HStack(spacing: 28) {
                            stat("STREAK", "\(game.streak)/\(game.needed)")
                            stat("BPM", game.bpm > 0 ? String(format: "%.0f", game.bpm) : "—")
                            stat("BEST", "\(game.best)")
                        }

                        ProgressView(value: Double(min(game.streak, game.needed)),
                                     total: Double(game.needed))
                            .tint(.orange)
                            .padding(.horizontal, 50)
                    }
                    .allowsHitTesting(false)

                    Spacer(minLength: 0)

                    if game.phase != .playing {
                        settingsPanel
                            .transition(.opacity)
                    }
                }
                .padding(.top, 4)
                .animation(.easeInOut(duration: 0.25), value: game.phase)

                // Smack effects
                ZStack {
                    ForEach(effects) { effect in
                        SmackView(effect: effect)
                    }
                }
                .allowsHitTesting(false)
            }
            .coordinateSpace(name: "stage")
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { game.importMusic(from: url) }
        }
        .onChange(of: game.phase) { newPhase in
            if newPhase == .stopped {
                withAnimation(.linear(duration: 0.5)) { shakeCount += 3 }
            }
        }
    }

    // MARK: Pieces

    private var settingsPanel: some View {
        VStack(spacing: 8) {
            Picker("Pulse", selection: $game.doubleTime) {
                Text("Quarter 107.5").tag(false)
                Text("Double 215").tag(true)
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Strict").font(.caption)
                Slider(value: $game.tolerance, in: 0.03...0.25)
                    .tint(.orange)
                Text("Loose").font(.caption)
            }
            .foregroundColor(.gray)

            Text(String(format: "Allowed error: ±%.0f BPM",
                        game.targetBPM * game.tolerance))
                .font(.caption)
                .foregroundColor(.gray)

            Button(game.musicName.map { "Music: \($0)" } ?? "Choose music file") {
                showImporter = true
            }
            .font(.footnote)
            .foregroundColor(.gray)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.07)))
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func fletcherCard(width: CGFloat, height: CGFloat) -> some View {
        let angry = game.phase == .stopped
        let border: Color = angry ? .red : (game.phase == .won ? .green : .orange)
        return ZStack {
            RoundedRectangle(cornerRadius: 18)
                .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.04)],
                                     startPoint: .top, endPoint: .bottom))
            fletcherImage
                .resizable()
                .scaledToFit()
                .foregroundColor(.gray)
                .padding(6)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(border, lineWidth: 3))
        .shadow(color: border.opacity(0.6), radius: 16)
        .modifier(ShakeEffect(shakes: shakeCount))
        .animation(.easeInOut(duration: 0.2), value: game.phase)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 22, weight: .heavy, design: .monospaced))
                .foregroundColor(.white)
            Text(title)
                .font(.caption2)
                .foregroundColor(.gray)
        }
    }

    private var stageBackground: some View {
        ZStack {
            Color.black
            glow(Color(red: 0.42, green: 0.22, blue: 0.04))
                .opacity(game.phase == .stopped || game.phase == .won ? 0 : 1)
            glow(Color(red: 0.6, green: 0.04, blue: 0.06))
                .opacity(game.phase == .stopped ? 1 : 0)
            glow(Color(red: 0.05, green: 0.42, blue: 0.2))
                .opacity(game.phase == .won ? 1 : 0)
        }
        .animation(.easeInOut(duration: 0.4), value: game.phase)
    }

    private func glow(_ color: Color) -> some View {
        RadialGradient(colors: [color, Color.black],
                       center: UnitPoint(x: 0.5, y: 0.3),
                       startRadius: 10,
                       endRadius: 560)
    }

    private var fletcherImage: Image {
        let angry = game.phase == .stopped
        let name = angry ? "fletcher_angry" : "fletcher_listening"
        for ext in ["png", "jpg", "jpeg", "heic"] {
            if let path = Bundle.main.path(forResource: name, ofType: ext),
               let ui = UIImage(contentsOfFile: path) {
                return Image(uiImage: ui)
            }
        }
        return Image(systemName: angry ? "exclamationmark.triangle.fill" : "ear")
    }

    private var messageColor: Color {
        switch game.phase {
        case .stopped: return .red
        case .won: return .green
        default: return .white
        }
    }

    private func spawnSmack(at point: CGPoint) {
        let effect = SmackEffect(point: point,
                                 word: words.randomElement() ?? "SMACK!",
                                 angle: Double.random(in: -14...14))
        effects.append(effect)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            effects.removeAll { $0.id == effect.id }
        }
    }
}

// MARK: - Drum

struct DrumView: View {
    let size: CGFloat
    let hit: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.55))
                .blur(radius: 14)
                .offset(y: 12)

            // Metal rim
            Circle()
                .fill(AngularGradient(
                    colors: [Color(white: 0.9), Color(white: 0.35), Color(white: 0.92),
                             Color(white: 0.3), Color(white: 0.9)],
                    center: .center))

            // Tuning lugs
            ForEach(0..<10, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(white: 0.75))
                    .frame(width: size * 0.045, height: size * 0.06)
                    .offset(y: -size * 0.47)
                    .rotationEffect(.degrees(Double(i) * 36))
            }

            // Red drum head
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 1.0, green: 0.28, blue: 0.22),
                             Color(red: 0.72, green: 0.05, blue: 0.08),
                             Color(red: 0.35, green: 0.0, blue: 0.03)],
                    center: .center,
                    startRadius: 0,
                    endRadius: size * 0.45))
                .padding(size * 0.07)

            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: 2)
                .padding(size * 0.2)

            // Shine
            Circle()
                .fill(LinearGradient(colors: [Color.white.opacity(0.28), Color.clear],
                                     startPoint: .topLeading,
                                     endPoint: .center))
                .padding(size * 0.07)
        }
        .frame(width: size, height: size)
        .scaleEffect(hit ? 0.93 : 1.0)
        .animation(.spring(response: 0.18, dampingFraction: 0.45), value: hit)
    }
}

// MARK: - Smack effect

struct SmackEffect: Identifiable {
    let id = UUID()
    let point: CGPoint
    let word: String
    let angle: Double
}

struct SmackView: View {
    let effect: SmackEffect
    @State private var go = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.orange, lineWidth: go ? 1 : 8)
                .frame(width: go ? 190 : 20, height: go ? 190 : 20)
                .opacity(go ? 0 : 1)

            ForEach(0..<8, id: \.self) { i in
                Capsule()
                    .fill(Color.yellow)
                    .frame(width: 4, height: 14)
                    .offset(y: go ? -80 : -20)
                    .rotationEffect(.degrees(Double(i) * 45))
                    .opacity(go ? 0 : 1)
            }

            Text(effect.word)
                .font(.system(size: 30, weight: .black, design: .rounded))
                .italic()
                .foregroundColor(.yellow)
                .shadow(color: .red, radius: 0, x: 2, y: 2)
                .rotationEffect(.degrees(effect.angle))
                .scaleEffect(go ? 1.25 : 0.4)
                .offset(y: go ? -55 : -10)
                .opacity(go ? 0 : 1)
        }
        .position(effect.point)
        .onAppear {
            withAnimation(.easeOut(duration: 0.5)) { go = true }
        }
    }
}

// MARK: - Tempo meter

struct TempoMeter: View {
    let bpm: Double
    let target: Double
    let tolerance: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let range = 0.25
            let greenW = w * CGFloat(min(tolerance / range, 1.0))
            let dev = bpm > 0
                ? max(-1.0, min(1.0, (bpm - target) / target / range))
                : 0.0

            ZStack {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule()
                    .fill(Color.green.opacity(0.35))
                    .frame(width: greenW)
                Rectangle()
                    .fill(Color.white.opacity(0.5))
                    .frame(width: 2)
                Circle()
                    .fill(bpm > 0 ? Color.orange : Color.gray)
                    .frame(width: 18, height: 18)
                    .offset(x: CGFloat(dev) * (w / 2 - 9))
                    .animation(.easeOut(duration: 0.12), value: bpm)
            }
        }
        .frame(height: 18)
    }
}

// MARK: - 7/4 beat dots

struct BeatDots: View {
    let beat: Int

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<7, id: \.self) { i in
                let active = beat > 0 && (beat - 1) % 7 == i
                Circle()
                    .fill(active
                          ? (i == 0 ? Color.red : Color.orange)
                          : Color.white.opacity(0.15))
                    .frame(width: i == 0 ? 16 : 11, height: i == 0 ? 16 : 11)
                    .scaleEffect(active ? 1.35 : 1.0)
                    .animation(.spring(response: 0.15, dampingFraction: 0.5), value: active)
            }
        }
        .frame(height: 20)
    }
}

// MARK: - Shake

struct ShakeEffect: GeometryEffect {
    var travel: CGFloat = 10
    var shakes: CGFloat

    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(
            CGAffineTransform(translationX: travel * sin(shakes * .pi * 2), y: 0)
        )
    }
}
