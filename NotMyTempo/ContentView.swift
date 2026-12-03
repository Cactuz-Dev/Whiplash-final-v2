import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var game = GameModel()
    @State private var touching = false
    @State private var showImporter = false

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if !touching {
                                touching = true
                                game.tap()
                            }
                        }
                        .onEnded { _ in touching = false }
                )

            VStack(spacing: 16) {
                Picker("Pulse", selection: $game.doubleTime) {
                    Text("Quarter 107.5").tag(false)
                    Text("Double 215").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(game.phase == .playing)
                .padding(.horizontal)

                fletcherImage
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 280)
                    .foregroundColor(.gray)
                    .padding(.horizontal)
                    .animation(.easeInOut(duration: 0.15), value: game.phase)
                    .allowsHitTesting(false)

                Text(game.message)
                    .font(.system(size: 34, weight: .heavy, design: .serif))
                    .multilineTextAlignment(.center)
                    .foregroundColor(color)
                    .padding(.horizontal)
                    .allowsHitTesting(false)

                Text(game.subtitle)
                    .font(.title3)
                    .foregroundColor(.gray)
                    .allowsHitTesting(false)

                Text(game.bpm > 0 ? String(format: "%.0f BPM", game.bpm) : "— BPM")
                    .font(.system(size: 22, weight: .medium, design: .monospaced))
                    .foregroundColor(.white.opacity(0.7))
                    .allowsHitTesting(false)

                ProgressView(value: Double(min(game.streak, game.needed)),
                             total: Double(game.needed))
                    .tint(.orange)
                    .padding(.horizontal, 40)
                    .allowsHitTesting(false)

                Spacer()

                if game.phase == .stopped || game.phase == .won {
                    Button("Try again") { game.reset() }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                }

                Button(game.musicName.map { "Music: \($0)" } ?? "Choose music file") {
                    showImporter = true
                }
                .font(.footnote)
                .foregroundColor(.gray)
                .disabled(game.phase == .playing)
                .padding(.bottom, 8)
            }
            .padding(.top, 8)
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { game.importMusic(from: url) }
        }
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

    private var color: Color {
        switch game.phase {
        case .stopped: return .red
        case .won: return .green
        default: return .white
        }
    }
}