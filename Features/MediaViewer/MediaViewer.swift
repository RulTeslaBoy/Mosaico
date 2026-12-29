import SwiftUI
import UIKit
import QuickLook
import AVKit
import UniformTypeIdentifiers
import Observation

struct MediaRoute: Identifiable {
    let asset: Asset
    var id: UUID { asset.id }
}

struct AssetThumbnail: View {
    let asset: Asset
    var height: CGFloat
    var canvas = false
    private var video: Bool { UTType(asset.typeIdentifier)?.conforms(to: .movie) == true }
    @State private var bitmap: DecodedImage?
    @State private var failed = false
    var body: some View {
        ZStack {
            if !canvas { RoundedRectangle(cornerRadius: 8).fill(Color(uiColor: .tertiarySystemFill)) }
            if let bitmap {
                Image(decorative: bitmap.image, scale: 1).resizable().scaledToFit()
                if video { Image(systemName: "play.fill").foregroundStyle(.white).shadow(radius: 3) }
            } else if failed {
                Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary)
            } else { ProgressView() }
        }
        .frame(height: height).clipped()
        .task(id: asset.id) {
            bitmap = nil; failed = false
            do {
                let url = try AssetStorage.url(for: asset.relativePath)
                let image = try await ImageDecoder.shared.poster(url, video: video, maxPixel: canvas ? 1280 : 640)
                if !Task.isCancelled { bitmap = image }
            } catch { if !Task.isCancelled { failed = true } }
        }.accessibilityLabel(asset.originalName)
    }
}

@MainActor @Observable final class MediaViewerModel {
    var metadata: AnimationMetadata?
    var bitmap: DecodedImage?
    var index = 0
    var playing = false
    var speed = 1.0
    var error: String?
    var exportURL: URL?
    private var request: Task<Void, Never>?
    private var playback: Task<Void, Never>?
    private var generation: UInt64 = 0
    let url: URL
    init(url: URL) { self.url = url }
    func load() async {
        do {
            let details = try await ImageDecoder.shared.metadata(url)
            try Task.checkCancellation()
            metadata = details
            seek(0)
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func seek(_ desired: Int) {
        cancelPlayback()
        guard let metadata else { return }
        error = nil
        index = min(max(0, desired), metadata.count - 1)
        exportURL = nil
        generation &+= 1
        let token = generation
        let current = index
        request?.cancel()
        bitmap = nil
        request = Task { [weak self] in
            guard let self else { return }
            do {
                let image = try await ImageDecoder.shared.frame(url, index: current)
                if !Task.isCancelled && token == generation { bitmap = image }
            } catch { if !Task.isCancelled && token == generation { self.error = error.localizedDescription } }
        }
    }
    func play() {
        guard let metadata, metadata.count > 1, !playing else { return }
        error = nil
        request?.cancel(); generation &+= 1; playing = true; exportURL = nil
        playback = Task { [weak self] in
            guard let self else { return }
            var next = index
            while !Task.isCancelled && playing {
                let start = ContinuousClock.now
                do {
                    let decoded = try await ImageDecoder.shared.frame(url, index: next)
                    try Task.checkCancellation()
                    index = next
                    bitmap = decoded
                    let delay = metadata.delays[next] / speed
                    try await Task.sleep(until: start.advanced(by: .seconds(delay)), clock: .continuous)
                    try Task.checkCancellation()
                    next = (next + 1) % metadata.count
                } catch {
                    if !Task.isCancelled { self.error = error.localizedDescription; playing = false }
                    break
                }
            }
        }
    }
    private func cancelPlayback() {
        playing = false
        playback?.cancel()
        playback = nil
    }
    func pause() {
        guard playing else { return }
        cancelPlayback()
        // Play cancels the initial seek. A fast pause must still display a frame.
        if bitmap == nil { seek(index) }
    }
    func stop() { cancelPlayback(); request?.cancel(); generation &+= 1 }
    func exportFrame() async {
        pause()
        let token = generation
        let chosen = index
        do {
            let file = try await ImageDecoder.shared.exportPNG(url, index: chosen)
            guard !Task.isCancelled, generation == token else {
                try? FileManager.default.removeItem(at: file)
                return
            }
            exportURL = file
        } catch {
            if !Task.isCancelled && generation == token { self.error = error.localizedDescription }
        }
    }
}

struct MediaViewerView: View {
    @Environment(\.dismiss) private var dismiss
    let asset: Asset
    var body: some View {
        Group {
            if let url = try? AssetStorage.url(for: asset.relativePath) {
                if UTType(asset.typeIdentifier)?.conforms(to: .image) == true {
                    ImageInspector(url: url, name: asset.originalName)
                } else if UTType(asset.typeIdentifier)?.conforms(to: .movie) == true {
                    MoviePreview(url: url)
                } else {
                    DocumentPreview(url: url)
                }
            } else { ContentUnavailableView("Archivo no disponible", systemImage: "doc") }
        }
        .navigationTitle(asset.originalName).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cerrar")) { dismiss() } } }
    }
}

private struct ImageInspector: View {
    @Environment(\.scenePhase) private var phase
    @State private var model: MediaViewerModel
    @Environment(\.verticalSizeClass) private var vertical
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = 1
    @GestureState private var magnification: CGFloat = 1
    let url: URL
    let name: String
    init(url: URL, name: String) {
        self.url = url; self.name = name
        _model = State(initialValue: MediaViewerModel(url: url))
    }
    var body: some View {
        GeometryReader { proxy in
            let compact = vertical == .compact || proxy.size.width >= 760
            let layout = compact ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 12))
            layout {
                artwork.frame(minHeight: compact ? 100 : proxy.size.height * 0.33)
                ScrollView {
                    if let meta = model.metadata { controls(meta) }
                    if let error = model.error { Text(error).font(.caption).foregroundStyle(.secondary) }
                }.scrollBounceBehavior(.basedOnSize)
                    .frame(width: compact ? min(proxy.size.width * 0.47, 400) : nil)
                    .frame(maxHeight: compact ? .infinity : model.metadata?.count == 1 ? 112 : 386)
            }.padding(.horizontal, 16).padding(.vertical, 8)
        }.background(Design.paper).task { await model.load() }
            .onDisappear { model.stop() }
            .onChange(of: phase) { _, phase in if phase != .active { model.pause() } }
    }

    private var artwork: some View {
            GeometryReader { geometry in
                ZStack {
                    Design.ink.opacity(0.045)
                    if let bitmap = model.bitmap {
                        Image(decorative: bitmap.image, scale: 1).resizable().scaledToFit()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .scaleEffect(min(max(1, scale * magnification), 5))
                            .gesture(MagnifyGesture().updating($magnification) { value, state, _ in state = value.magnification }
                                .onEnded { value in scale = min(max(1, scale * value.magnification), 5) })
                            .onTapGesture(count: 2) { scale = 1 }
                            .accessibilityLabel(name)
                    } else if model.error != nil {
                        DocumentPreview(url: url)
                    } else { ProgressView() }
                }.clipped()
            }
    }

    private func controls(_ meta: AnimationMetadata) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                if meta.count > 1 {
                    ArchiveMark(number: model.index + 1, title: tr("de ") + String(meta.count))
                }
                Text("\(meta.width) × \(meta.height) px").fixedSize()
            }.font(.system(.caption, design: .monospaced))
            if meta.count > 1 {
                filmstrip(meta)
                VStack(spacing: 0) {
                    Slider(value: Binding(get: { Double(model.index) }, set: { model.seek(Int($0.rounded())) }),
                           in: 0...Double(meta.count - 1), step: 1).accessibilityLabel(tr("Fotograma"))
                    HStack {
                        Text("\(meta.elapsed(at: model.index), specifier: "%.2f") / \(meta.duration, specifier: "%.2f") s")
                        Spacer()
                        Text("\(meta.delays[model.index] * 1000, specifier: "%.0f") ms")
                    }.font(.system(.caption, design: .monospaced))
                }
                transport(meta)
                HStack(spacing: 0) {
                    ForEach([0.25, 0.5, 1.0, 2.0], id: \.self) { speed in
                        Button { model.speed = speed } label: {
                            Text("\(speed, specifier: "%g")×").font(.system(.subheadline, design: .monospaced))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(model.speed == speed ? Design.paper : Design.ink)
                                .background(model.speed == speed ? Design.ink : Color.clear)
                        }.accessibilityAddTraits(model.speed == speed ? .isSelected : [])
                    }
                }.buttonStyle(.plain).overlay { Rectangle().strokeBorder(Design.rule) }
                    .accessibilityLabel(tr("Velocidad"))
            }
            HStack {
                Button(tr("Extraer PNG"), systemImage: "square.and.arrow.down") { Task { await model.exportFrame() } }
                if let url = model.exportURL { ShareLink(item: url) { Label(tr("Compartir"), systemImage: "square.and.arrow.up") } }
            }.frame(minHeight: 44).font(.subheadline.weight(.semibold))
        }
    }

    private func filmstrip(_ meta: AnimationMetadata) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 6) {
                    ForEach(0..<meta.count, id: \.self) { frame in
                        Button { model.seek(frame) } label: {
                            FrameThumbnail(url: url, index: frame, selected: model.index == frame)
                        }.buttonStyle(.plain).id(frame)
                    }
                }
            }.scrollIndicators(.hidden).frame(height: 72)
                .onChange(of: model.index) { _, frame in
                    if !model.playing { proxy.scrollTo(frame, anchor: .center) }
                }
                .onChange(of: model.playing) { _, playing in
                    if !playing {
                        withAnimation(Design.motion(reduced: reduceMotion)) { proxy.scrollTo(model.index, anchor: .center) }
                    }
                }
        }
    }

    private func transport(_ meta: AnimationMetadata) -> some View {
        HStack(spacing: 0) {
            Button { model.seek(0) } label: { ToolGlyph(symbol: "backward.end.fill") }.accessibilityLabel(tr("Primer fotograma"))
            Spacer()
            Button { model.seek(model.index - 1) } label: { ToolGlyph(symbol: "chevron.left") }.accessibilityLabel(tr("Fotograma anterior"))
            Spacer()
            Button { model.playing ? model.pause() : model.play() } label: {
                ToolGlyph(symbol: model.playing ? "pause.fill" : "play.fill").foregroundStyle(Design.accent)
            }.accessibilityLabel(model.playing ? tr("Pausa") : tr("Reproducir"))
            Spacer()
            Button { model.seek(model.index + 1) } label: { ToolGlyph(symbol: "chevron.right") }.accessibilityLabel(tr("Fotograma siguiente"))
            Spacer()
            Button { model.seek(meta.count - 1) } label: { ToolGlyph(symbol: "forward.end.fill") }.accessibilityLabel(tr("Último fotograma"))
        }.buttonStyle(.plain)
    }
}

private struct FrameThumbnail: View {
    let url: URL
    let index: Int
    let selected: Bool
    @State private var bitmap: DecodedImage?
    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(Color(uiColor: .tertiarySystemFill))
                if let bitmap { Image(decorative: bitmap.image, scale: 1).resizable().scaledToFit() }
                else { Image(systemName: "photo").foregroundStyle(.secondary) }
            }.frame(width: 52, height: 43).clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(selected ? Design.accent : .clear, lineWidth: 2) }
            Text(String(format: "%02d", index + 1)).font(.system(.caption2, design: .monospaced)).foregroundStyle(selected ? Design.accent : Design.ink)
        }
        .accessibilityLabel(tr("Fotograma") + " \(index + 1)")
        .task(id: index) {
            do {
                let decoded = try await ImageDecoder.shared.frame(url, index: index, maxPixel: 100)
                if !Task.isCancelled { bitmap = decoded }
            } catch { /* placeholder remains */ }
        }
        .onDisappear { bitmap = nil }
    }
}

private struct MoviePreview: View {
    @State private var player: AVPlayer
    init(url: URL) { _player = State(initialValue: AVPlayer(url: url)) }
    var body: some View { VideoPlayer(player: player).onDisappear { player.pause() } }
}

struct DocumentPreview: UIViewControllerRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController(); controller.dataSource = context.coordinator; return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {
        if context.coordinator.url != url { context.coordinator.url = url; controller.reloadData() }
    }
    @MainActor final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { url as NSURL }
    }
}
