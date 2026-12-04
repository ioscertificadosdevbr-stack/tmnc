import SwiftUI
import UIKit
import ImageIO
import AVKit
import AVFoundation
import WebKit
import CryptoKit
import SceneKit
import PhotosUI
import UniformTypeIdentifiers

// `fontDesign` was introduced in iOS 16.1. Keep the project’s iOS 16.0
// deployment target while applying the rounded design on supported systems.
private struct RoundedFontDesignCompatibility: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.1, *) {
            content.fontDesign(.rounded)
        } else {
            content
        }
    }
}

private struct ClockEntryView: UIViewControllerRepresentable {
    let onContinue: () -> Void

    func makeUIViewController(context: Context) -> ClockViewController {
        guard let controller = ClockViewController.makeRoot() else {
            fatalError("Não foi possível criar o controller raiz do relógio.")
        }
        controller.onContinue = onContinue
        return controller
    }

    func updateUIViewController(_ controller: ClockViewController, context: Context) {
        controller.onContinue = onContinue
    }
}

private struct PatchPreview: View {
    let url: URL?
    let modelURL: URL?
    let fallbackSymbol: String
    let tint: Color
    let isAnimating: Bool
    let size: CGFloat
    @State private var rotation = 0.0

    init(url: URL?, modelURL: URL? = nil, fallbackSymbol: String, tint: Color, isAnimating: Bool, size: CGFloat) {
        self.url = url
        self.modelURL = modelURL
        self.fallbackSymbol = fallbackSymbol
        self.tint = tint
        self.isAnimating = isAnimating
        self.size = size
    }

    var body: some View {
        Group {
            if let url {
                RemoteMediaImage(url: url, fallbackSymbol: fallbackSymbol, tint: tint)
            } else if let modelURL {
                RemoteUSDZPreview(url: modelURL, tint: tint)
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .background(Color.clear)
        .compositingGroup()
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        .rotationEffect(.degrees(rotation))
        .onAppear(perform: updateRotation)
        .onChange(of: isAnimating) { _ in updateRotation() }
    }

    private func updateRotation() {
        guard isAnimating else { rotation = 0; return }
        rotation = 0
        withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) { rotation = 360 }
    }

    private var placeholder: some View {
        Image(systemName: fallbackSymbol)
            .font(.system(size: size * 0.43, weight: .medium))
            .foregroundStyle(tint)
        .frame(width: size, height: size)
        .background(tint.opacity(0.08))
    }
}

private struct RemoteUSDZPreview: View {
    let url: URL
    let tint: Color
    @State private var scene: SCNScene?

    var body: some View {
        Group {
            if let scene {
                SceneKitUSDZPreview(scene: scene)
            } else {
                Image(systemName: "cube.transparent")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(tint.opacity(0.08))
            }
        }
        .task(id: url) {
            scene = nil
            guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
                  let (temporaryURL, response) = try? await URLSession.shared.download(from: url),
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let byteCount = (try? FileManager.default.attributesOfItem(atPath: temporaryURL.path)[.size]) as? NSNumber,
                  byteCount.intValue <= 24 * 1_024 * 1_024,
                  let handle = try? FileHandle(forReadingFrom: temporaryURL),
                  let header = try? handle.read(upToCount: 4),
                  header == Data([0x50, 0x4B, 0x03, 0x04]) else { return }
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("tropa-preview-\(UUID().uuidString).usdz")
            do {
                try FileManager.default.moveItem(at: temporaryURL, to: destination)
                guard !Task.isCancelled else { try? FileManager.default.removeItem(at: destination); return }
                scene = try SCNScene(url: destination, options: [.checkConsistency: true])
            } catch {
                try? FileManager.default.removeItem(at: destination)
            }
        }
    }
}

private struct SceneKitUSDZPreview: UIViewRepresentable {
    let scene: SCNScene

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.autoenablesDefaultLighting = true
        view.allowsCameraControl = false
        view.antialiasingMode = .multisampling4X
        configure(scene)
        view.scene = scene
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        if view.scene !== scene {
            configure(scene)
            view.scene = scene
        }
    }

    private func configure(_ scene: SCNScene) {
        let root = scene.rootNode
        let bounds = root.boundingBox
        let center = SCNVector3(
            (bounds.min.x + bounds.max.x) * 0.5,
            (bounds.min.y + bounds.max.y) * 0.5,
            (bounds.min.z + bounds.max.z) * 0.5
        )
        root.position = SCNVector3(-center.x, -center.y, -center.z)
        let radius = max(abs(bounds.max.x - bounds.min.x), max(abs(bounds.max.y - bounds.min.y), abs(bounds.max.z - bounds.min.z)))
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.zNear = 0.001
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0, max(radius * 2.8, 0.35))
        root.addChildNode(cameraNode)
        if root.action(forKey: "tropa-master-preview-spin") == nil {
            let spin = SCNAction.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 12)
            root.runAction(.repeatForever(spin), forKey: "tropa-master-preview-spin")
        }
    }
}

@MainActor
private final class OpeningAudioPlayback: ObservableObject {
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var activeRemoteURL: URL?
    private var loadTask: Task<Void, Never>?

    func play(_ remoteURL: URL?) {
        guard let remoteURL,
              remoteURL.scheme?.lowercased() == "https",
              remoteURL.user == nil,
              remoteURL.password == nil else {
            stop()
            return
        }
        if activeRemoteURL == remoteURL, let player {
            player.play()
            return
        }
        loadTask?.cancel()
        stop(clearURL: false)
        activeRemoteURL = remoteURL
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let localURL = try await self.downloadAudio(remoteURL)
                guard !Task.isCancelled, self.activeRemoteURL == remoteURL else { return }
                let audioSession = AVAudioSession.sharedInstance()
                try audioSession.setCategory(.playback, mode: .default, options: [])
                try audioSession.setActive(true)
                let queue = AVQueuePlayer()
                queue.isMuted = false
                queue.volume = 1
                let item = AVPlayerItem(url: localURL)
                self.looper = AVPlayerLooper(player: queue, templateItem: item)
                self.player = queue
                queue.play()
            } catch {
                guard !Task.isCancelled else { return }
                self.activeRemoteURL = nil
            }
        }
    }

    func pause() { player?.pause() }

    func stop() { stop(clearURL: true) }

    private func stop(clearURL: Bool) {
        loadTask?.cancel()
        loadTask = nil
        player?.pause()
        player?.removeAllItems()
        player = nil
        looper = nil
        if clearURL { activeRemoteURL = nil }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func downloadAudio(_ remoteURL: URL) async throws -> URL {
        var request = URLRequest(url: remoteURL, timeoutInterval: 45)
        request.setValue("audio/*,video/mp4,application/octet-stream;q=0.8", forHTTPHeaderField: "Accept")
        let cacheDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TropaMaster/OpeningAudio", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let key = SHA256.hash(data: Data(remoteURL.absoluteString.utf8))
            .map { String(format: "%02x", $0) }.joined()
        do {
            let (temporaryURL, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let mime = (response.mimeType ?? "").lowercased()
            let ext = Self.audioExtension(url: remoteURL, mime: mime)
            guard let ext else { throw URLError(.cannotDecodeContentData) }
            let attributes = try FileManager.default.attributesOfItem(atPath: temporaryURL.path)
            guard let bytes = (attributes[.size] as? NSNumber)?.intValue,
                  bytes > 0, bytes <= 16 * 1_024 * 1_024 else { throw URLError(.dataLengthExceedsMaximum) }
            let destination = cacheDirectory.appendingPathComponent("\(key).\(ext)")
            for oldFile in (try? FileManager.default.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil)) ?? []
            where oldFile.lastPathComponent.hasPrefix(key + ".") {
                try? FileManager.default.removeItem(at: oldFile)
            }
            try FileManager.default.moveItem(at: temporaryURL, to: destination)
            return destination
        } catch {
            let cached = try? FileManager.default.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil)
                .first(where: { $0.lastPathComponent.hasPrefix(key + ".") })
            if let cached, FileManager.default.fileExists(atPath: cached.path) { return cached }
            throw error
        }
    }

    private static func audioExtension(url: URL, mime: String) -> String? {
        let allowed = Set(["mp3", "m4a", "mp4", "aac", "wav", "wave"])
        let pathExtension = url.pathExtension.lowercased()
        if allowed.contains(pathExtension) { return pathExtension == "wave" ? "wav" : pathExtension }
        switch mime {
        case "audio/mpeg", "audio/mp3", "audio/x-mp3": return "mp3"
        case "audio/mp4", "audio/x-m4a", "audio/m4a": return "m4a"
        case "video/mp4", "application/mp4": return "mp4"
        case "audio/aac", "audio/aacp": return "aac"
        case "audio/wav", "audio/wave", "audio/x-wav", "audio/vnd.wave": return "wav"
        default: return nil
        }
    }
}

private struct RemoteMediaImage: View {
    let url: URL
    let fallbackSymbol: String
    let tint: Color
    @StateObject private var loader = RemoteMediaImageLoader()

    var body: some View {
        Group {
            if let image = loader.image {
                AnimatedBannerImage(image: image)
            } else {
                Image(systemName: fallbackSymbol)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(tint.opacity(0.08))
            }
        }
        .clipped()
        .task(id: url) {
            await loader.load(url)
        }
    }
}

@MainActor
private final class RemoteMediaImageLoader: ObservableObject {
    @Published private(set) var image: UIImage?

    func load(_ url: URL) async {
        image = nil
        let loaded = await RemoteMediaImageCache.shared.image(for: url)
        guard !Task.isCancelled else { return }
        image = loaded
    }
}

@MainActor
private final class RemoteMediaImageCache {
    static let shared = RemoteMediaImageCache()

    private let memory = NSCache<NSURL, UIImage>()
    private let freshnessWindow: TimeInterval = 60 * 60
    private let lastCheckPrefix = "devwilltech.remoteMedia.lastCheck.v1."

    func image(for url: URL) async -> UIImage? {
        guard url.isFileURL || (url.scheme?.lowercased() == "https" && url.user == nil && url.password == nil) else {
            return nil
        }
        let cacheKey = SHA256.hash(data: Data(url.absoluteString.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let lastCheck = UserDefaults.standard.double(forKey: lastCheckPrefix + cacheKey)
        if let cached = memory.object(forKey: url as NSURL),
           Date().timeIntervalSince1970 - lastCheck < freshnessWindow {
            return cached
        }
        let fileURL = mediaDirectory.appendingPathComponent(cacheKey, isDirectory: false)
        let existingData = url.isFileURL ? try? Data(contentsOf: url) : try? Data(contentsOf: fileURL)
        let existingImage = existingData.flatMap(Self.decodeImage)
        if let existingImage, url.isFileURL {
            memory.setObject(existingImage, forKey: url as NSURL)
            return existingImage
        }

        if let existingImage, Date().timeIntervalSince1970 - lastCheck < freshnessWindow {
            memory.setObject(existingImage, forKey: url as NSURL)
            return existingImage
        }

        var request = URLRequest(url: url, timeoutInterval: 60)
        request.cachePolicy = .reloadRevalidatingCacheData
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let downloadedImage = Self.decodeImage(data) else {
            if let existingImage {
                memory.setObject(existingImage, forKey: url as NSURL)
                return existingImage
            }
            return nil
        }

        do {
            try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Keep the successfully decoded image available for this session even
            // if the device cannot persist the cache file.
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastCheckPrefix + cacheKey)
        memory.setObject(downloadedImage, forKey: url as NSURL)
        return downloadedImage
    }

    private var mediaDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return support.appendingPathComponent("DevWillTech/RemoteMedia", isDirectory: true)
    }

    private static func decodeImage(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0 else { return nil }
        if frameCount == 1 {
            guard let frame = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            return UIImage(cgImage: frame)
        }

        var frames: [UIImage] = []
        var duration: TimeInterval = 0
        frames.reserveCapacity(frameCount)
        for index in 0..<frameCount {
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: frame))
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber)?.doubleValue
                ?? (gif?[kCGImagePropertyGIFDelayTime] as? NSNumber)?.doubleValue
                ?? 0.1
            duration += max(0.02, delay)
        }
        guard !frames.isEmpty else { return nil }
        return UIImage.animatedImage(with: frames, duration: max(0.02, duration)) ?? frames.first
    }
}

private struct DevWillTechSearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DevWillTechPalette.accent)
            TextField(prompt, text: $text)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .foregroundStyle(DevWillTechPalette.white)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DevWillTechPalette.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Limpar pesquisa")
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 44)
        .devWillTechGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), fallback: DevWillTechPalette.surface)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
    }
}

private enum DevWillTechPalette {
    private static func adaptive(dark: UIColor, light: UIColor) -> Color {
        Color(uiColor: UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light })
    }
    // DevWillTech signature: deep black, graphite and controlled golden light.
    static let background = adaptive(dark: UIColor(red: 0x10 / 255.0, green: 0x11 / 255.0, blue: 0x14 / 255.0, alpha: 1), light: UIColor(red: 0.965, green: 0.962, blue: 0.945, alpha: 1))
    static let surface = adaptive(dark: UIColor(red: 0x19 / 255.0, green: 0x1B / 255.0, blue: 0x20 / 255.0, alpha: 1), light: UIColor(red: 1.0, green: 1.0, blue: 0.985, alpha: 1))
    static let raised = adaptive(dark: UIColor(red: 0x22 / 255.0, green: 0x25 / 255.0, blue: 0x2B / 255.0, alpha: 1), light: UIColor(red: 0.915, green: 0.905, blue: 0.875, alpha: 1))
    static let line = adaptive(dark: UIColor(red: 0x30 / 255.0, green: 0x33 / 255.0, blue: 0x3A / 255.0, alpha: 1), light: UIColor(red: 0.45, green: 0.33, blue: 0.02, alpha: 0.20))
    static let muted = adaptive(dark: UIColor(red: 0xA6 / 255.0, green: 0xA6 / 255.0, blue: 0xA6 / 255.0, alpha: 1), light: UIColor(red: 0.38, green: 0.36, blue: 0.32, alpha: 1))
    static let soft = adaptive(dark: UIColor(red: 0xD8 / 255.0, green: 0xD8 / 255.0, blue: 0xD8 / 255.0, alpha: 1), light: UIColor(red: 0.22, green: 0.21, blue: 0.18, alpha: 1))
    static let white = adaptive(dark: UIColor(red: 0xF2 / 255.0, green: 0xF2 / 255.0, blue: 0xF2 / 255.0, alpha: 1), light: UIColor(red: 0.08, green: 0.08, blue: 0.075, alpha: 1))
    static let accent = adaptive(dark: UIColor(red: 0xFF / 255.0, green: 0xC8 / 255.0, blue: 0x00 / 255.0, alpha: 1), light: UIColor(red: 0.82, green: 0.57, blue: 0.0, alpha: 1))
    static let accentSecondary = adaptive(dark: UIColor(red: 0xFF / 255.0, green: 0xD8 / 255.0, blue: 0x4D / 255.0, alpha: 1), light: UIColor(red: 0.68, green: 0.43, blue: 0.0, alpha: 1))
    // Warm yellow is reserved for headings and important tutorial labels;
    // paragraph copy stays neutral for comfortable reading in both themes.
    static let textHighlight = adaptive(dark: UIColor(red: 0xFF / 255.0, green: 0xD8 / 255.0, blue: 0x4D / 255.0, alpha: 1), light: UIColor(red: 0.53, green: 0.34, blue: 0.015, alpha: 1))
    static let bodyText = adaptive(dark: UIColor(red: 0xF2 / 255.0, green: 0xF2 / 255.0, blue: 0xF2 / 255.0, alpha: 1), light: UIColor(red: 0.20, green: 0.19, blue: 0.16, alpha: 1))
    static let neon = adaptive(dark: UIColor(red: 0xEF / 255.0, green: 0xFF / 255.0, blue: 0x00 / 255.0, alpha: 1), light: UIColor(red: 0.72, green: 0.58, blue: 0.0, alpha: 1))
    static let onAccent = adaptive(dark: UIColor(red: 0.035, green: 0.035, blue: 0.035, alpha: 1), light: UIColor(red: 0.035, green: 0.035, blue: 0.035, alpha: 1))
}

private struct AnimatedBannerImage: UIViewRepresentable {
    let image: UIImage
    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.backgroundColor = .clear
        view.isOpaque = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.animationRepeatCount = 0
        return view
    }
    func updateUIView(_ view: UIImageView, context: Context) {
        view.image = image
        view.startAnimating()
    }
}

private struct RemoteGIFBanner: View {
    let url: URL?
    let width: CGFloat?
    let height: CGFloat
    let cornerRadius: CGFloat
    let accessibilityText: String
    @State private var image: UIImage?
    @State private var loadFailed = false

    init(
        url: URL?,
        width: CGFloat? = nil,
        height: CGFloat = 154,
        cornerRadius: CGFloat = 23,
        accessibilityText: String = "Banner animado da loja"
    ) {
        self.url = url
        self.width = width
        self.height = height
        self.cornerRadius = cornerRadius
        self.accessibilityText = accessibilityText
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let image {
                    AnimatedBannerImage(image: image)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                } else {
                    LinearGradient(colors: [DevWillTechPalette.accentSecondary.opacity(0.16), DevWillTechPalette.raised, DevWillTechPalette.surface, DevWillTechPalette.background], startPoint: .topLeading, endPoint: .bottomTrailing)
                    VStack(spacing: 5) {
                        Image(systemName: loadFailed ? "photo.badge.exclamationmark" : "sparkles")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(DevWillTechPalette.muted.opacity(0.62))
                        if loadFailed {
                            Text("MÍDIA INDISPONÍVEL")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(1.0)
                                .foregroundStyle(DevWillTechPalette.muted)
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .frame(maxWidth: width ?? .infinity)
        .frame(width: width, height: height)
        .accessibilityLabel(accessibilityText)
        .task(id: url) {
            image = nil
            loadFailed = false
            guard let url else { return }
            let loaded = await RemoteMediaImageCache.shared.image(for: url)
            guard !Task.isCancelled else { return }
            image = loaded
            loadFailed = loaded == nil
        }
    }
}

private enum StoreVisualMediaRole: String, Equatable, Sendable {
    case banner
    case icon
}

private enum StoreVisualMediaError: LocalizedError {
    case fileTooLarge
    case invalidImage
    case unsupportedAnimation
    case unreasonableDimensions
    case storageUnavailable

    var errorDescription: String? {
        switch self {
        case .fileTooLarge: return "O arquivo excede o limite de 25 MB."
        case .invalidImage: return "O arquivo não contém uma imagem válida."
        case .unsupportedAnimation: return "Este formato de animação não é suportado. Use um GIF."
        case .unreasonableDimensions: return "A imagem tem dimensões ou quantidade de quadros excessivas. Use até 4096 px por lado e um GIF menor."
        case .storageUnavailable: return "Não foi possível salvar a mídia no armazenamento do app."
        }
    }
}

private enum StoreVisualMedia {
    private static let maximumFileBytes = 25 * 1_024 * 1_024
    private static let maximumDimension: Int64 = 4_096
    private static let maximumFrames = 120
    private static let maximumTotalPixels: Int64 = 40_000_000
    private static let bannerKey = "devwilltech.store.visualMedia.banner.v1"
    private static let iconKey = "devwilltech.store.visualMedia.icon.v1"

    static func storedURL(for role: StoreVisualMediaRole) -> URL? {
        let key = role == .banner ? bannerKey : iconKey
        guard let raw = UserDefaults.standard.string(forKey: key) else { return nil }
        let url = URL(fileURLWithPath: raw).standardizedFileURL
        guard url.isFileURL,
              url.deletingLastPathComponent() == mediaDirectory.standardizedFileURL,
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    @discardableResult
    static func importFile(from sourceURL: URL, for role: StoreVisualMediaRole) throws -> URL {
        let hasScope = sourceURL.startAccessingSecurityScopedResource()
        defer { if hasScope { sourceURL.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
        return try importData(data, fileExtension: sourceURL.pathExtension, for: role)
    }

    @discardableResult
    static func importData(_ data: Data, fileExtension sourceExtension: String, for role: StoreVisualMediaRole) throws -> URL {
        guard data.count <= maximumFileBytes else { throw StoreVisualMediaError.fileTooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw StoreVisualMediaError.invalidImage
        }
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0 else { throw StoreVisualMediaError.invalidImage }
        guard frameCount <= maximumFrames else { throw StoreVisualMediaError.unreasonableDimensions }

        let typeIdentifier = (CGImageSourceGetType(source) as String?) ?? ""
        let isGIF = typeIdentifier.caseInsensitiveCompare("com.compuserve.gif") == .orderedSame
        if frameCount > 1, !isGIF { throw StoreVisualMediaError.unsupportedAnimation }

        var totalPixels: Int64 = 0
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 32
        ] as CFDictionary
        for index in 0..<frameCount {
            guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                  let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.int64Value,
                  let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.int64Value,
                  width > 0, height > 0,
                  width <= maximumDimension, height <= maximumDimension else {
                throw StoreVisualMediaError.unreasonableDimensions
            }
            totalPixels += width * height
            guard totalPixels <= maximumTotalPixels else {
                throw StoreVisualMediaError.unreasonableDimensions
            }
            guard CGImageSourceCreateThumbnailAtIndex(source, index, thumbnailOptions) != nil else {
                throw StoreVisualMediaError.invalidImage
            }
        }

        let ext = sourceExtension.lowercased()
        let allowedExtensions: Set<String> = ["gif", "png", "jpg", "jpeg", "heic", "heif", "webp", "tif", "tiff"]
        let fileExtension = allowedExtensions.contains(ext) ? ext : (isGIF ? "gif" : "img")
        let directory = mediaDirectory
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent("\(role.rawValue)-\(UUID().uuidString).\(fileExtension)")
            try data.write(to: destination, options: .atomic)
            let key = role == .banner ? bannerKey : iconKey
            let previous = storedURL(for: role)
            UserDefaults.standard.set(destination.path, forKey: key)
            removeManagedFile(previous)
            return destination
        } catch {
            throw StoreVisualMediaError.storageUnavailable
        }
    }

    static func reset(_ role: StoreVisualMediaRole? = nil) {
        let roles = role.map { [$0] } ?? [.banner, .icon]
        for item in roles {
            let key = item == .banner ? bannerKey : iconKey
            let previous = storedURL(for: item)
            UserDefaults.standard.removeObject(forKey: key)
            removeManagedFile(previous)
        }
    }

    private static func removeManagedFile(_ url: URL?) {
        guard let url,
              url.standardizedFileURL.deletingLastPathComponent() == mediaDirectory.standardizedFileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private static var mediaDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return support.appendingPathComponent("DevWillTech/RemoteMedia", isDirectory: true)
    }
}

private struct PremiumLobbyCategoryHeader: View {
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "crown.fill")
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(Color(red: 1.0, green: 0.83, blue: 0.30))
            Text(title.uppercased())
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.0)
                .foregroundStyle(Color(red: 1.0, green: 0.88, blue: 0.58))
                .lineLimit(2)
                .minimumScaleFactor(0.78)
            Text("PREMIUM")
                .font(.system(size: 8, weight: .black, design: .rounded))
                .tracking(0.7)
                .foregroundStyle(Color(red: 0.22, green: 0.035, blue: 0.025))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(LinearGradient(colors: [Color(red: 1.0, green: 0.88, blue: 0.34), Color(red: 1.0, green: 0.57, blue: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
            Spacer(minLength: 2)
            Text(String(format: "%02d", count))
                .font(.system(size: 11, weight: .black, design: .monospaced))
                .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.42))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(LinearGradient(colors: [Color(red: 0.34, green: 0.035, blue: 0.025), Color(red: 0.20, green: 0.025, blue: 0.02), Color(red: 0.30, green: 0.12, blue: 0.025)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(LinearGradient(colors: [Color(red: 1.0, green: 0.80, blue: 0.22), Color(red: 0.95, green: 0.16, blue: 0.08)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.5))
        .shadow(color: Color.red.opacity(0.20), radius: 9, y: 3)
        .accessibilityElement(children: .combine)
    }
}

private enum StoreAccentTone: String, CaseIterable, Identifiable {
    case gold
    case red
    case blue
    case violet
    case green
    case cyan
    case orange
    case rose
    case teal
    case ice
    case silver

    var id: String { rawValue }
    var title: String {
        switch self {
        case .gold: return "Ouro"
        case .red: return "Vermelho"
        case .blue: return "Azul"
        case .violet: return "Violeta"
        case .green: return "Verde"
        case .cyan: return "Ciano"
        case .orange: return "Laranja"
        case .rose: return "Rosa"
        case .teal: return "Turquesa"
        case .ice: return "Gelo"
        case .silver: return "Prata"
        }
    }
    var color: Color {
        switch self {
        case .gold: return Color(red: 1.00, green: 0.77, blue: 0.08)
        case .red: return Color(red: 0.94, green: 0.20, blue: 0.16)
        case .blue: return Color(red: 0.24, green: 0.54, blue: 0.98)
        case .violet: return Color(red: 0.64, green: 0.39, blue: 0.96)
        case .green: return Color(red: 0.20, green: 0.74, blue: 0.47)
        case .cyan: return Color(red: 0.16, green: 0.72, blue: 0.82)
        case .orange: return Color(red: 1.00, green: 0.42, blue: 0.12)
        case .rose: return Color(red: 0.93, green: 0.31, blue: 0.55)
        case .teal: return Color(red: 0.08, green: 0.64, blue: 0.57)
        case .ice: return Color(red: 0.52, green: 0.82, blue: 1.00)
        case .silver: return Color(red: 0.73, green: 0.78, blue: 0.86)
        }
    }
}

private enum StoreCloudScale: String, CaseIterable, Identifiable {
    case small, medium, large
    var id: String { rawValue }
    var title: String {
        switch self { case .small: return "Pequena"; case .medium: return "Média"; case .large: return "Grande" }
    }
    var multiplier: CGFloat {
        switch self { case .small: return 0.62; case .medium: return 1.0; case .large: return 1.42 }
    }
}

private enum StoreCloudStyle: String, CaseIterable, Identifiable {
    case nebula, aurora, ember
    var id: String { rawValue }
    var title: String {
        switch self { case .nebula: return "Nebulosa"; case .aurora: return "Aurora"; case .ember: return "Brasa" }
    }
    var symbol: String {
        switch self { case .nebula: return "sparkles"; case .aurora: return "sun.horizon.fill"; case .ember: return "flame.fill" }
    }
}

private enum PremiumActivationVisuals {
    static let gradient = LinearGradient(
        colors: [Color(red: 0.91, green: 0.13, blue: 0.09), Color(red: 1.00, green: 0.48, blue: 0.06), Color(red: 1.00, green: 0.79, blue: 0.18)],
        startPoint: .leading,
        endPoint: .trailing
    )
    static let glow = Color(red: 1.00, green: 0.54, blue: 0.12)
}

private enum StoreTab: String, CaseIterable, Identifiable {
    case tutorial
    case mira
    case visual
    case info

    var id: String { rawValue }
    var title: String {
        switch self {
        case .tutorial: return "Tutorial"
        case .mira: return "Mira"
        case .visual: return "Visual"
        case .info: return "Info"
        }
    }
    var icon: String {
        switch self {
        case .tutorial: return "book.closed.fill"
        case .mira: return "scope"
        case .visual: return "person.crop.circle.fill"
        case .info: return "info.circle.fill"
        }
    }
    var usesCharacterMark: Bool {
        if case .visual = self { return true }
        return false
    }
    var subtitle: String {
        switch self {
        case .tutorial: return "Orientações de uso e avisos importantes."
        case .mira: return "Ative e restaure módulos com confirmação real."
        case .visual: return "Personalize seus módulos visuais."
        case .info: return "Licenças e ajustes do app."
        }
    }
}

private struct DevWillTechGlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let fallback: Color

    func body(content: Content) -> some View {
        content.background {
            shape.fill(fallback)
                .overlay { shape.fill(.ultraThinMaterial) }
                .overlay { shape.stroke(.white.opacity(0.12), lineWidth: 1) }
        }
    }
}

private extension View {
    func devWillTechGlass<S: Shape>(in shape: S, fallback: Color) -> some View {
        modifier(DevWillTechGlassSurface(shape: shape, fallback: fallback))
    }
}

struct ContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var remoteIntegration = RemoteIntegration.shared
    @AppStorage("devwilltech.appAppearance") private var appearanceMode = "dark"
    @AppStorage("devwilltech.visualAccentTone") private var visualAccentToneID = StoreAccentTone.gold.rawValue
    @AppStorage("devwilltech.openingSoundEnabled") private var openingSoundEnabled = true
    @AppStorage("devwilltech.cloudsEnabled") private var cloudsEnabled = true
    @AppStorage("devwilltech.customVisualMediaEnabled") private var customVisualMediaEnabled = true
    @AppStorage("devwilltech.cloudScale") private var cloudScaleID = StoreCloudScale.medium.rawValue
    @AppStorage("devwilltech.cloudStyle") private var cloudStyleID = StoreCloudStyle.nebula.rawValue
    @StateObject private var openingAudioPlayback = OpeningAudioPlayback()

    @State private var selectedTab: StoreTab = .tutorial
    @State private var activeSheet: StoreSheet?
    @State private var activeOperation: PatchOperationPresentation?
    @State private var patchActionStates: [String: PatchActionState] = [:]
    @State private var passwordValue = ""
    @State private var restorePatch: RemotePatch?
    @State private var restoreChangedPaths: [String] = []
    @State private var showRestoreConfirmation = false
    @State private var didOpenAccessFromClock = false
    @State private var miraSearchText = ""
    @State private var visualSearchText = ""
    @State private var localBannerMediaURL = StoreVisualMedia.storedURL(for: .banner)
    @State private var localIconMediaURL = StoreVisualMedia.storedURL(for: .icon)
    @State private var showingVisualMediaImporter = false
    @State private var visualMediaImportRole: StoreVisualMediaRole = .banner
    @State private var visualMediaMessage: String?
    @State private var bannerPhotoSelection: PhotosPickerItem?
    @State private var iconPhotoSelection: PhotosPickerItem?

    private var selectedVisualAccentTone: StoreAccentTone {
        StoreAccentTone(rawValue: visualAccentToneID) ?? .gold
    }
    private var selectedVisualAccent: Color { selectedVisualAccentTone.color }
    private var selectedCloudScale: StoreCloudScale { StoreCloudScale(rawValue: cloudScaleID) ?? .medium }
    private var selectedCloudStyle: StoreCloudStyle { StoreCloudStyle(rawValue: cloudStyleID) ?? .nebula }
    private var activeBannerURL: URL? {
        guard customVisualMediaEnabled else { return nil }
        return remoteIntegration.bannerGifURL ?? localBannerMediaURL
    }
    private var activeStoreIconURL: URL? {
        guard customVisualMediaEnabled else { return nil }
        return remoteIntegration.storeImageURL ?? localIconMediaURL
    }

    var body: some View {
        contentRoot
        .preferredColorScheme(appearanceMode == "light" ? .light : .dark)
        .modifier(RoundedFontDesignCompatibility())
        .tint(selectedVisualAccent)
        .scrollContentBackground(.hidden)
        .toolbarBackground(DevWillTechDesign.background, for: .navigationBar)
        .toolbarColorScheme(appearanceMode == "light" ? .light : .dark, for: .navigationBar)
        .task {
            await remoteIntegration.restoreSavedSession()
        }
        .onChange(of: remoteIntegration.licensed) { isLicensed in
            guard isLicensed else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86)) {
                selectedTab = .mira
            }
        }
        .onChange(of: didOpenAccessFromClock) { isOpen in
            if isOpen {
                Task { await remoteIntegration.refreshStoreContentFromSite() }
                if openingSoundEnabled { openingAudioPlayback.play(remoteIntegration.openingAudioURL) }
            } else {
                openingAudioPlayback.stop()
            }
        }
        .onChange(of: openingSoundEnabled) { enabled in
            if enabled && didOpenAccessFromClock { openingAudioPlayback.play(remoteIntegration.openingAudioURL) }
            else if !enabled { openingAudioPlayback.stop() }
        }
        .onChange(of: remoteIntegration.openingAudioURL) { url in
            if didOpenAccessFromClock && openingSoundEnabled { openingAudioPlayback.play(url) }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                if didOpenAccessFromClock && openingSoundEnabled { openingAudioPlayback.play(remoteIntegration.openingAudioURL) }
            } else {
                openingAudioPlayback.pause()
            }
        }
        .onChange(of: bannerPhotoSelection) { item in
            guard let item else { return }
            Task { await importVisualPhoto(item, for: .banner) }
        }
        .onChange(of: iconPhotoSelection) { item in
            guard let item else { return }
            Task { await importVisualPhoto(item, for: .icon) }
        }
        .sheet(item: $activeSheet) { sheet in
            activeSheetView(for: sheet)
        }
        .alert("Arquivos alterados", isPresented: $showRestoreConfirmation) {
            Button("Cancelar", role: .cancel) { restorePatch = nil }
            Button("Restaurar mesmo assim", role: .destructive) {
                guard let patch = restorePatch else { return }
                Task { await performToggle(patch, enabled: false, allowChangedTargets: true) }
            }
        } message: {
            Text(restoreChangedPaths.prefix(5).joined(separator: "\n") + (restoreChangedPaths.count > 5 ? "\n…" : "") + "\n\nAlguns arquivos mudaram depois da aplicação. Restaurar substituirá essas alterações pelos backups originais.")
        }
    }


    @ViewBuilder
    private var contentRoot: some View {
        ZStack {
            DevWillTechScreenBackdrop()
            if didOpenAccessFromClock {
                ZStack {
                    AmbientMotionBackground()
                    if remoteIntegration.isRestoringSession {
                        restoringSession
                            .transition(.opacity)
                    } else if let state = accessGateKind, !remoteIntegration.isEnteringReplacementKey {
                        AccessStatusView(state: state, service: remoteIntegration) {
                            Task { await remoteIntegration.refreshSessionNow() }
                        }
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                    } else if remoteIntegration.licensed {
                        authenticatedStore
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                    } else {
                        DevWillTechKeyEntryView(service: remoteIntegration) { patch in
                            requestToggle(patch, enabled: false)
                        }
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.985)))
                    }
                    if let activeOperation {
                        PatchOperationOverlay(operation: activeOperation, reduceMotion: reduceMotion)
                            .transition(.opacity)
                            .zIndex(20)
                    }
                    if !remoteIntegration.licensed {
                        VStack {
                            Spacer(minLength: 0)
                            bottomNavigation
                        }
                        .transition(.opacity)
                        .zIndex(5)
                    }
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.995)))
            } else {
                ClockEntryView {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                        didOpenAccessFromClock = true
                    }
                }
                .ignoresSafeArea()
                .transition(.opacity)
            }
            if didOpenAccessFromClock && cloudsEnabled {
                FallingGoldenClouds(tint: selectedVisualAccent, scale: selectedCloudScale.multiplier, style: selectedCloudStyle)
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
                    .zIndex(30)
            }
        }
    }

    @ViewBuilder
    private func activeSheetView(for sheet: StoreSheet) -> some View {
            switch sheet.content {
                case let .confirmation(patch, enabled):
                    PatchConfirmationSheet(patch: patch, isInjection: enabled, onCancel: {
                        activeSheet = nil
                    }, onConfirm: {
                        activeSheet = nil
                        if !reduceMotion { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                        Task { await performToggle(patch, enabled: enabled, riskConfirmed: enabled && patch.risk) }
                    })
            case let .proActivation(patch):
                ProActivationSheet(
                    patchName: patch.name,
                    key: $remoteIntegration.licenseKey,
                    isLoading: remoteIntegration.isLoading,
                    errorMessage: remoteIntegration.errorMessage,
                    onCancel: { activeSheet = nil },
                    onActivate: {
                        Task {
                            await remoteIntegration.activateOrValidate(key: remoteIntegration.licenseKey)
                            guard remoteIntegration.permissionDenialMessage(for: patch) == nil else {
                                if remoteIntegration.errorMessage == nil {
                                    remoteIntegration.errorMessage = remoteIntegration.permissionDenialMessage(for: patch)
                                }
                                return
                            }
                            activeSheet = nil
                            try? await Task.sleep(nanoseconds: 350_000_000)
                            await performToggle(patch, enabled: true, riskConfirmed: patch.risk)
                        }
                    }
                )
            case let .details(patch):
                PatchDetailsSheet(
                    patch: patch,
                    showsCustomMedia: customVisualMediaEnabled,
                    category: categoryName(patch),
                    statusTitle: statusTitle(for: patch),
                    statusColor: statusColor(for: patch),
                    isActive: remoteIntegration.isPatchActive(patch.id)
                ) {
                    activeSheet = nil
                }
            case let .result(result):
                PatchOperationResultSheet(result: result, onClose: {
                    activeSheet = nil
                }, onRefresh: {
                    activeSheet = nil
                    Task { await remoteIntegration.refreshSessionNow() }
                })
            case let .password(patch):
                PatchPasswordSheet(
                    patchName: patch.name,
                    password: $passwordValue,
                    onCancel: {
                        remoteIntegration.discardPendingPackage(for: patch.id)
                        passwordValue = ""
                        activeSheet = nil
                    },
                    onUnlock: {
                        let value = passwordValue
                        activeSheet = nil
                        if !reduceMotion { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                        Task { await performToggle(patch, enabled: true, password: value, riskConfirmed: true) }
                    }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)

            }
    }

    private var accessGateKind: AccessGateKind? {
        let status = remoteIntegration.globalStatus.lowercased()
        let code = remoteIntegration.licenseErrorCode?.lowercased()
        if status == "banned" || code == "device_banned" { return .banned }
        switch code {
        case "key_expired", "license_expired": return .keyExpired
        case "key_revoked", "license_revoked": return .keyRevoked
        case "key_not_found", "license_not_found", "key_deleted", "license_required": return .keyMissing
        case "device_limit_reached", "max_devices_reached", "device_limit": return .deviceLimit
        case "license_suspended": return .keyDisabled
        case "license_blocked": return .banned
        case "activation_invalid": return .invalidKey
        case "rate_limited": return .connection
        case "bad_request": return .invalidKey
        case "hwid_mismatch", "device_mismatch": return .deviceMismatch
        case "license_inactive": return .keyDisabled
        case "invalid_key", "license_invalid": return .invalidKey
        case "maintenance": return .maintenance
        case "offline", "service_offline": return .offline
        case "updating", "update": return .updating
        case "old_version", "old-version": return .oldVersion
        default: break
        }
        if !remoteIntegration.isConfigured { return .configuration }
        if !remoteIntegration.hasSavedLicenseKey { return nil }
        if !remoteIntegration.hasServiceResponse { return .connection }
        guard !remoteIntegration.serviceAllowed else { return nil }
        switch status {
        case "maintenance": return .maintenance
        case "offline": return .offline
        case "updating", "update": return .updating
        case "old_version", "old-version": return .oldVersion
        case "banned": return .banned
        default: return .offline
        }
    }

    private var restoringSession: some View {
        VStack(spacing: 22) {
            DevWillTechBrandMark(size: 68)
            ProgressView().tint(DevWillTechPalette.accent).scaleEffect(1.05)
            VStack(spacing: 5) {
                Text("Verificando sua licença")
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.white)
                Text("\(remoteIntegration.storeName) · sessão protegida")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DevWillTechPalette.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
        .background {
            Circle()
                .fill(DevWillTechPalette.accent.opacity(0.14))
                .frame(width: 230, height: 230)
                .blur(radius: 42)
                .scaleEffect(reduceMotion ? 1 : 1.08)
        }
    }

    private var authenticatedStore: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                storeHeader
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        ZStack(alignment: .topLeading) {
                            switch selectedTab {
                            case .tutorial: tutorialView
                            case .mira: patchCatalog
                            case .visual: skinsView
                            case .info: licenseInfo
                            }
                        }
                        .id(selectedTab.rawValue)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .move(edge: .trailing).combined(with: .opacity).combined(with: .scale(scale: 0.985)),
                                    removal: .move(edge: .leading).combined(with: .opacity)
                                )
                        )
                        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84), value: selectedTab)
                        PremiumCreditsLabel()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)
                            .padding(.bottom, 12)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 104)
                }
                .refreshable { await remoteIntegration.updatePackagesFromUserRequest() }
            }
            bottomNavigation
                .padding(.bottom, 8)
                .zIndex(5)
        }
    }

    private var storeHeader: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                if let storeImageURL = activeStoreIconURL {
                    RemoteGIFBanner(
                        url: storeImageURL,
                        width: 40,
                        height: 40,
                        cornerRadius: 12,
                        accessibilityText: "Imagem animada da loja"
                    )
                } else {
                    DevWillTechBrandMark(size: 40)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(remoteIntegration.storeName)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(DevWillTechPalette.accent)
                        .shadow(color: DevWillTechPalette.accent.opacity(0.48), radius: 8)
                    Text("TROPA MASTER")
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .tracking(1.7)
                        .foregroundStyle(DevWillTechPalette.neon)
                    Text("SISTEMA ATIVO")
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(DevWillTechPalette.muted)
                }
                Spacer(minLength: 4)
                DevWillTechStatusIndicator(
                    title: remoteIntegration.serviceAllowed ? "OK" : "SYNC",
                    active: remoteIntegration.serviceAllowed
                )
                DevWillTechInteractiveIcon(
                    systemName: appearanceMode == "dark" ? "sun.max.fill" : "moon.fill",
                    accessibilityLabel: appearanceMode == "dark" ? "Mudar para tema claro" : "Mudar para tema escuro"
                ) {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        appearanceMode = appearanceMode == "dark" ? "light" : "dark"
                    }
                }
            }
            if selectedTab != .mira {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(selectedTab.title)
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .tracking(-0.8)
                        .foregroundStyle(DevWillTechPalette.white)
                    Text(selectedTab.subtitle)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(DevWillTechPalette.muted)
                }
                Spacer(minLength: 12)
                Button {
                    if !reduceMotion { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    Task { await remoteIntegration.refreshSessionNow() }
                } label: {
                    Group {
                        if remoteIntegration.isSyncing {
                            ProgressView().controlSize(.small).tint(DevWillTechPalette.accent)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .semibold))
                        }
                    }
                    .foregroundStyle(DevWillTechPalette.white)
                    .frame(width: 42, height: 42)
                    .background(DevWillTechPalette.surface, in: Circle())
                    .overlay(Circle().stroke(DevWillTechPalette.line, lineWidth: 1))
                }
                .disabled(remoteIntegration.isSyncing)
                .accessibilityLabel(remoteIntegration.isSyncing ? "Sincronizando" : "Sincronizar agora")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, selectedTab == .mira ? 4 : 18)
    }

    private var patchCatalog: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text("iOS \(remoteIntegration.iosVersion)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(DevWillTechPalette.soft)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .devWillTechGlass(in: Capsule(), fallback: DevWillTechPalette.surface)
                Spacer(minLength: 0)
                Button {
                    if !reduceMotion { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    Task { await remoteIntegration.refreshSessionNow() }
                } label: {
                    Group {
                        if remoteIntegration.isSyncing { ProgressView().controlSize(.small).tint(DevWillTechPalette.accent) }
                        else { Image(systemName: "arrow.clockwise").font(.system(size: 13, weight: .semibold)) }
                    }
                    .foregroundStyle(DevWillTechPalette.white)
                    .frame(width: 36, height: 36)
                    .devWillTechGlass(in: Circle(), fallback: DevWillTechPalette.surface)
                    .overlay(Circle().stroke(DevWillTechPalette.line, lineWidth: 1))
                }
                .disabled(remoteIntegration.isSyncing)
                .accessibilityLabel(remoteIntegration.isSyncing ? "Sincronizando" : "Sincronizar agora")
            }
            if let bannerURL = activeBannerURL {
                RemoteGIFBanner(url: bannerURL)
            }
            Text("PESQUISAR")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.8)
                .foregroundStyle(DevWillTechPalette.accentSecondary)
            DevWillTechSearchField(text: $miraSearchText, prompt: "Pesquisar")
            Button {
                if !reduceMotion { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                Task { await remoteIntegration.updatePackagesFromUserRequest() }
            } label: {
                HStack(spacing: 8) {
                    if remoteIntegration.isUpdatingRemotePackages {
                        ProgressView().controlSize(.small).tint(DevWillTechPalette.onAccent)
                    } else {
                        Image(systemName: "arrow.down.circle.fill")
                    }
                    Text("ATUALIZAR")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(1.1)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .foregroundStyle(DevWillTechPalette.onAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(DevWillTechPalette.accent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(remoteIntegration.isUpdatingRemotePackages)
            .accessibilityLabel("ATUALIZAR")

            if let message = remoteIntegration.gateMessage, !message.isEmpty {
                statusNotice(message, symbol: "exclamationmark.circle")
            }
            if let error = remoteIntegration.errorMessage, !error.isEmpty {
                statusNotice(error, symbol: "arrow.triangle.2.circlepath")
            }

            if miraPatches.isEmpty {
                if !miraSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    emptyState(
                        symbol: "magnifyingglass",
                        title: "Nenhum resultado",
                        message: "Nenhum recurso da Mira corresponde à pesquisa."
                    )
                } else if miraPatches.isEmpty && remoteIntegration.isSyncing {
                    VStack(spacing: 10) {
                        PatchSkeletonCard()
                        PatchSkeletonCard()
                    }
                    .accessibilityLabel("Carregando catálogo")
                } else if miraPatches.isEmpty && remoteIntegration.errorMessage != nil {
                    emptyState(
                        symbol: "wifi.exclamationmark",
                        title: "Não foi possível carregar",
                        message: remoteIntegration.errorMessage ?? "Confira a conexão e sincronize novamente."
                    )
                    Button {
                        if !reduceMotion { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                        Task { await remoteIntegration.refreshSessionNow() }
                    } label: {
                        Label("Tentar sincronizar", systemImage: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(DevWillTechPalette.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    emptyState(
                        symbol: "square.stack.3d.up",
                        title: "Seu catálogo está vazio",
                        message: "Quando houver conteúdo disponível, ele aparecerá aqui."
                    )
                }
            } else {
                ForEach(miraCategoryNames, id: \.self) { category in
                    categorySection(category, patches: miraPatches.filter { categoryName($0) == category })
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: miraPatches.map(\.id))
    }

    private var skinsView: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                DevWillTechCharacterMark(size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text("VISUAL")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(DevWillTechPalette.muted)
                    Text("Módulos visuais")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.white)
                }
                Spacer()
                Text("\(skinPatches.count) visuais")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.soft)
            }
            visualAccentSelector
            cloudControlSettings
            visualMediaSettings
            Text("PESQUISAR")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.8)
                .foregroundStyle(DevWillTechPalette.accentSecondary)
            DevWillTechSearchField(text: $visualSearchText, prompt: "Pesquisar")
            if skinPatches.isEmpty {
                emptyState(
                    symbol: visualSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "person.crop.square" : "magnifyingglass",
                    title: visualSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Nenhum visual disponível" : "Nenhum resultado",
                    message: visualSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Seus módulos visuais aparecerão aqui." : "Nenhum visual corresponde à pesquisa."
                )
            } else {
                DevWillTechSectionHeader(title: "MÓDULOS DISPONÍVEIS", count: skinPatches.count)
                ForEach(skinPatches) { patch in
                    patchCard(patch)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: skinPatches.map(\.id))
        .fileImporter(
            isPresented: $showingVisualMediaImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            importVisualMedia(result)
        }

    }

    private var visualAccentSelector: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("COR DE DESTAQUE")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(DevWillTechPalette.accentSecondary)
                Spacer()
                Text(selectedVisualAccentTone.title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(selectedVisualAccent)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(StoreAccentTone.allCases) { tone in
                        let isSelected = selectedVisualAccentTone == tone
                        Button {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                                visualAccentToneID = tone.rawValue
                            }
                        } label: {
                            Circle()
                                .fill(tone.color)
                                .frame(width: 28, height: 28)
                                .overlay(Circle().stroke(Color.white.opacity(isSelected ? 0.95 : 0.32), lineWidth: isSelected ? 1.8 : 0.8))
                                .overlay {
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 11, weight: .black))
                                            .foregroundStyle(Color.white)
                                            .shadow(color: .black.opacity(0.4), radius: 2)
                                    }
                                }
                                .padding(4)
                                .background(tone.color.opacity(isSelected ? 0.17 : 0), in: Circle())
                                .overlay(Circle().stroke(isSelected ? tone.color.opacity(0.8) : .clear, lineWidth: 1))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Cor de destaque: \(tone.title)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 3)
                .padding(.horizontal, 2)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
    }

    private var cloudControlSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("NUVENS DE FUNDO")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(DevWillTechPalette.accentSecondary)
                Spacer()
                Text(selectedCloudStyle.title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(selectedVisualAccent)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(StoreCloudStyle.allCases) { style in
                        let selected = selectedCloudStyle == style
                        Button {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { cloudStyleID = style.rawValue }
                        } label: {
                            Label(style.title, systemImage: style.symbol)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(selected ? DevWillTechPalette.onAccent : DevWillTechPalette.soft)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(selected ? selectedVisualAccent : DevWillTechPalette.raised, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            HStack {
                Text("TAMANHO")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(DevWillTechPalette.muted)
                Spacer()
                Text(selectedCloudScale.title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(selectedVisualAccent)
            }
            HStack(spacing: 8) {
                ForEach(StoreCloudScale.allCases) { scale in
                    let selected = selectedCloudScale == scale
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { cloudScaleID = scale.rawValue }
                    } label: {
                        Text(scale.title)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(selected ? DevWillTechPalette.onAccent : DevWillTechPalette.soft)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(selected ? selectedVisualAccent : DevWillTechPalette.raised, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
    }

    private var visualMediaSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MÍDIA")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.8)
                .foregroundStyle(DevWillTechPalette.accentSecondary)
            Text("GIF DO BANNER")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(DevWillTechPalette.muted)
            HStack(spacing: 8) {
                PhotosPicker(selection: $bannerPhotoSelection, matching: .images, preferredItemEncoding: .current, photoLibrary: .shared()) {
                    Label("Galeria", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(selectedVisualAccent)
                Button {
                    visualMediaImportRole = .banner
                    showingVisualMediaImporter = true
                } label: {
                    Label("Arquivos", systemImage: "folder").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(selectedVisualAccent)
            }
            Text(!customVisualMediaEnabled ? "Mídias visuais desligadas." : (remoteIntegration.bannerGifURL != nil ? "GIF publicado pelo site em uso." : (localBannerMediaURL == nil ? "Usando banner padrão do servidor." : "GIF/imagem local selecionado para o banner.")))
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(DevWillTechPalette.muted)
            if customVisualMediaEnabled, let bannerURL = activeBannerURL {
                RemoteGIFBanner(url: bannerURL, height: 72, cornerRadius: 13)
            }

            Text("ÍCONE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(DevWillTechPalette.muted)
            HStack(spacing: 8) {
                PhotosPicker(selection: $iconPhotoSelection, matching: .images, preferredItemEncoding: .current, photoLibrary: .shared()) {
                    Label("Galeria", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(selectedVisualAccent)
                Button {
                    visualMediaImportRole = .icon
                    showingVisualMediaImporter = true
                } label: {
                    Label("Arquivos", systemImage: "folder").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(selectedVisualAccent)
            }
            Text(!customVisualMediaEnabled ? "Ícone padrão de energia em uso." : (remoteIntegration.storeImageURL != nil ? "Ícone publicado pelo site em uso." : (localIconMediaURL == nil ? "Ícone padrão de energia em uso." : "Imagem local selecionada para o ícone.")))
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(DevWillTechPalette.muted)
            if customVisualMediaEnabled, let iconURL = activeStoreIconURL {
                RemoteGIFBanner(url: iconURL, width: 52, height: 52, cornerRadius: 14, accessibilityText: "Prévia do ícone selecionado")
            }

            Button {
                StoreVisualMedia.reset()
                localBannerMediaURL = nil
                localIconMediaURL = nil
                visualMediaMessage = "Mídias locais removidas; o padrão de energia voltou a ser usado."
            } label: {
                Label("Restaurar padrão", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(.plain)
            .disabled(localBannerMediaURL == nil && localIconMediaURL == nil)

            if let visualMediaMessage {
                Text(visualMediaMessage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DevWillTechPalette.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 12, weight: .semibold, design: .rounded))
        .foregroundStyle(DevWillTechPalette.white)
        .padding(14)
        .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
    }

    private func importVisualMedia(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let sourceURL = urls.first else {
            if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled {
                visualMediaMessage = error.localizedDescription
            }
            return
        }
        let role = visualMediaImportRole
        visualMediaMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let savedURL = try StoreVisualMedia.importFile(from: sourceURL, for: role)
                DispatchQueue.main.async {
                    if role == .banner { localBannerMediaURL = savedURL }
                    else { localIconMediaURL = savedURL }
                    visualMediaMessage = "Arquivo original salvo localmente, sem recompressão."
                }
            } catch {
                let message = error.localizedDescription
                DispatchQueue.main.async { visualMediaMessage = message }
            }
        }
    }

    @MainActor
    private func importVisualPhoto(_ item: PhotosPickerItem, for role: StoreVisualMediaRole) async {
        visualMediaMessage = nil
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw StoreVisualMediaError.invalidImage
            }
            let fileExtension = item.supportedContentTypes.compactMap(\.preferredFilenameExtension).first ?? "img"
            let savedURL = try await Task.detached(priority: .userInitiated) {
                try StoreVisualMedia.importData(data, fileExtension: fileExtension, for: role)
            }.value
            if role == .banner { localBannerMediaURL = savedURL }
            else { localIconMediaURL = savedURL }
            visualMediaMessage = "Imagem salva e aplicada neste aparelho."
        } catch {
            visualMediaMessage = error.localizedDescription
        }
        if role == .banner { bannerPhotoSelection = nil }
        else { iconPhotoSelection = nil }
    }

    private var skinPatches: [RemotePatch] {
        sortedPatches.filter { isVisualPatch($0) && matchesSearch($0, query: visualSearchText) }
    }

    private var miraPatches: [RemotePatch] {
        sortedPatches.filter { !isVisualPatch($0) && matchesSearch($0, query: miraSearchText) }
    }

    private func matchesSearch(_ patch: RemotePatch, query: String) -> Bool {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        guard !normalizedQuery.isEmpty else { return true }
        let searchable = [
            patch.name,
            patch.category ?? "",
            patch.module ?? "",
            patch.description ?? "",
            patch.downloadURL?.lastPathComponent ?? ""
        ].joined(separator: " ")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        return searchable.localizedStandardContains(normalizedQuery)
    }

    private func isVisualPatch(_ patch: RemotePatch) -> Bool {
        if let module = patch.module?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !module.isEmpty {
            if ["visual", "visuais", "skin", "skins"].contains(module) { return true }
            if ["mira", "injector", "injetor"].contains(module) { return false }
        }
        let category = categoryName(patch).lowercased()
        let name = patch.name.lowercased()
        return category.contains("visual") || category.contains("skin") || category == "global"
            || name.contains("visual") || name.contains("skin")
    }

    private func isPremiumPatch(_ patch: RemotePatch) -> Bool {
        let searchable = [patch.name, patch.category ?? "", patch.module ?? ""].joined(separator: " ").lowercased()
        if searchable.contains("lobby") { return true }
        let isFortyPercent = searchable.contains("40%")
            || (searchable.contains("40") && (searchable.contains("ativ") || searchable.contains("ativação")))
        if isFortyPercent || isVisualPatch(patch) { return false }
        let isMiraResource = searchable.contains("mira") || searchable.contains(" hs ") || searchable.hasPrefix("hs ")
        if isMiraResource { return false }
        if patch.premiumOnly { return true }
        if let requiredTier = patch.requiredTier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            return ["pro", "premium", "owner", "admin"].contains(requiredTier)
        }
        return false
    }

    private func patchIcon(for patch: RemotePatch) -> String {
        isVisualPatch(patch) ? "person.fill" : "scope"
    }


    private var licenseInfo: some View {
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 5) {
                Text("INFORMAÇÕES")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(DevWillTechPalette.accentSecondary)
                Text("Licenças e controles")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.white)
            }
            .padding(.bottom, 2)

            infoCard(symbol: "plus.circle.fill", title: "ADICIONAR LICENÇA", subtitle: "Inclua uma key sem remover as existentes") {
                VStack(alignment: .leading, spacing: 12) {
                    SecureField("Cole ou digite a nova chave", text: $remoteIntegration.licenseKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .submitLabel(.go)
                        .onSubmit {
                            Task { await remoteIntegration.activateOrValidate(key: remoteIntegration.licenseKey) }
                        }
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .padding(12)
                        .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Text("BASIC e PRO vencem separadamente. Keys novas do mesmo plano ficam junto às atuais; o prazo final vem do servidor.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DevWillTechPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        Task { await remoteIntegration.activateOrValidate(key: remoteIntegration.licenseKey) }
                    } label: {
                        HStack {
                            if remoteIntegration.isLoading { ProgressView().tint(DevWillTechPalette.onAccent) }
                            Text("Ativar licença adicional")
                            Spacer()
                            Image(systemName: "arrow.right")
                        }
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.onAccent)
                        .padding(13)
                        .background(DevWillTechPalette.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(remoteIntegration.isLoading || remoteIntegration.licenseKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let message = remoteIntegration.errorMessage, !message.isEmpty {
                        Text(message)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(DevWillTechPalette.soft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            infoCard(symbol: "checkmark.shield.fill", title: "LICENÇA E PLANO", subtitle: "Validade independente por plano") {
                infoRow(symbol: "checkmark.shield.fill", title: "Vínculo", value: remoteIntegration.licensed ? "Ativa somente neste aparelho" : "Aguardando validação")
                infoDivider
                infoRow(symbol: "person.fill", title: "BASIC", value: planLicenseSummary(active: remoteIntegration.hasBasicLicense, expiresAt: remoteIntegration.basicLicenseExpiresAt))
                infoDivider
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    infoRow(symbol: "timer", title: "Tempo BASIC", value: planLicenseRemaining(active: remoteIntegration.hasBasicLicense, expiresAt: remoteIntegration.basicLicenseExpiresAt, now: timeline.date), monospaced: true)
                }
                infoDivider
                infoRow(symbol: "crown.fill", title: "PRO", value: planLicenseSummary(active: remoteIntegration.hasProLicense, expiresAt: remoteIntegration.proLicenseExpiresAt))
                infoDivider
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    infoRow(symbol: "timer", title: "Tempo PRO", value: planLicenseRemaining(active: remoteIntegration.hasProLicense, expiresAt: remoteIntegration.proLicenseExpiresAt, now: timeline.date), monospaced: true)
                }
                infoDivider
                infoRow(symbol: "key.fill", title: "Token", value: remoteIntegration.maskedLicenseKey)
                if let maxDevices = remoteIntegration.licenseMaxDevices {
                    infoDivider
                    infoRow(symbol: "iphone.gen3", title: "Limite de aparelhos", value: "\(maxDevices) \(maxDevices == 1 ? "aparelho" : "aparelhos")")
                }
            }

            infoCard(symbol: "iphone.gen3", title: "ESTE DISPOSITIVO", subtitle: "Identificação e última verificação") {
                infoRow(symbol: "iphone", title: "Modelo", value: remoteIntegration.deviceModelName)
                infoDivider
                infoRow(symbol: "gearshape", title: "Versão do iOS", value: remoteIntegration.iosVersion)
                infoDivider
                infoRow(symbol: "number", title: "ID do aparelho", value: "••••\(remoteIntegration.deviceIdentifierSuffix)", monospaced: true)
                infoDivider
                infoRow(symbol: "arrow.triangle.2.circlepath", title: "Última verificação", value: formattedDate(remoteIntegration.lastVerifiedAt))
            }

            iosCompatibilityInfo

            infoCard(symbol: "slider.horizontal.3", title: "EFEITOS E MÍDIA", subtitle: "Controles deste aparelho") {
                VStack(spacing: 0) {
                    infoPreferenceToggle(
                        symbol: "waveform",
                        title: "Som de abertura",
                        subtitle: remoteIntegration.openingAudioURL == nil ? "Aguardando áudio do site" : "Em loop após o relógio",
                        isOn: $openingSoundEnabled
                    )
                    infoDivider
                    infoPreferenceToggle(
                        symbol: "cloud.fill",
                        title: "Nuvens animadas",
                        subtitle: "Mostrar nuvens no app",
                        isOn: $cloudsEnabled
                    )
                    infoDivider
                    infoPreferenceToggle(
                        symbol: "photo.stack.fill",
                        title: "GIFs e ícones",
                        subtitle: customVisualMediaEnabled ? "Ativos; desligar usa energia padrão" : "Ocultos; energia padrão em uso",
                        isOn: $customVisualMediaEnabled
                    )
                }
            }

        }
    }

    private func infoCard<Content: View>(symbol: String, title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 11) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DevWillTechPalette.accent)
                    .frame(width: 36, height: 36)
                    .background(DevWillTechPalette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(DevWillTechPalette.accentSecondary)
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DevWillTechPalette.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 2)
            content()
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 14)
        .background(LinearGradient(colors: [DevWillTechPalette.surface, DevWillTechPalette.raised.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
    }

    private func infoPreferenceToggle(symbol: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(selectedVisualAccent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.white)
                Text(subtitle)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(DevWillTechPalette.muted)
            }
            Spacer(minLength: 4)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .tint(selectedVisualAccent)
                .accessibilityLabel(title)
        }
        .padding(.vertical, 9)
    }

    private var localTutorialSections: [(title: String, icon: String, body: [String])] {
        [
            ("Abra o FF", "gamecontroller.fill", ["Entre no FF e aguarde o carregamento até 40%."]),
            ("Ative o módulo", "switch.2", ["Volte ao aplicativo e toque em Injetar."]),
            ("Desative no lobby", "arrow.uturn.backward", ["Retorne ao FF e, quando entrar no lobby, toque em Desativar."])
        ]
    }

    private var displayedTutorialSections: [(title: String, icon: String, body: [String])] {
        guard let remote = remoteIntegration.tutorial, !remote.sections.isEmpty else {
            return localTutorialSections
        }
        return remote.sections.map {
            (
                title: $0.title,
                icon: tutorialSymbol($0.icon),
                body: $0.body
            )
        }
    }

    private var displayedTutorialTitle: String {
        let title = remoteIntegration.tutorial?.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? "Passo a passo" : title
    }

    private func tutorialSymbol(_ icon: String?) -> String {
        switch icon?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "key": return "key.fill"
        case "square.grid.2x2": return "square.grid.2x2.fill"
        case "shield": return "checkmark.shield.fill"
        case "arrow.uturn.backward": return "arrow.uturn.backward"
        case "bubble.left.and.bubble.right": return "bubble.left.and.bubble.right.fill"
        case let value? where !value.isEmpty: return value
        default: return "book.closed.fill"
        }
    }

    private var tutorialView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DevWillTechPalette.accent)
                    .frame(width: 42, height: 42)
                    .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("TUTORIAL")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.8)
                        .foregroundStyle(DevWillTechPalette.muted)
                    Text(displayedTutorialTitle)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.textHighlight)
                }
            }

            if remoteIntegration.tutorialModules.count > 1 {
                Picker("Módulo", selection: Binding(
                    get: { remoteIntegration.selectedTutorialModuleID ?? remoteIntegration.tutorialModules[0].id },
                    set: { remoteIntegration.selectTutorialModule(id: $0) }
                )) {
                    ForEach(remoteIntegration.tutorialModules) { module in
                        Text(module.title).tag(module.id)
                    }
                }
                .pickerStyle(.menu)
                .tint(DevWillTechPalette.accent)
            }

            if let videos = remoteIntegration.tutorial?.videos, !videos.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("VÍDEOS DO TUTORIAL")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.8)
                        .foregroundStyle(DevWillTechPalette.accentSecondary)
                    ForEach(videos) { video in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(video.title)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(DevWillTechPalette.white)
                            TutorialVideoPlayer(video: video)
                                .frame(height: 190)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
                .padding(14)
                .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
            }
            VStack(spacing: 0) {
                ForEach(Array(displayedTutorialSections.enumerated()), id: \.offset) { index, section in
                    if index > 0 { tutorialDivider }
                    tutorialStep(
                        number: String(format: "%02d", index + 1),
                        title: section.title,
                        message: section.body.joined(separator: " "),
                        symbol: section.icon
                    )
                }
            }
            .padding(.horizontal, 15)
            .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text("Esse método é obrigatório somente para HS.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(DevWillTechPalette.soft)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DevWillTechPalette.raised.opacity(0.72), in: RoundedRectangle(cornerRadius: 15, style: .continuous))

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .bold))
                Text("Usar de forma indevida pode ocasionar punições.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color(red: 1.0, green: 0.62, blue: 0.31))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color.orange.opacity(0.18), lineWidth: 1))
        }
    }

    private var tutorialDivider: some View {
        Rectangle().fill(DevWillTechPalette.line).frame(height: 1).padding(.leading, 51)
    }

    private func tutorialStep(number: String, title: String, message: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(DevWillTechPalette.raised).frame(width: 38, height: 38)
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(DevWillTechPalette.accent)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(number).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(DevWillTechPalette.accentSecondary)
                    Text(title).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(DevWillTechPalette.textHighlight)
                }
                Text(message)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .lineSpacing(4)
                    .foregroundStyle(DevWillTechPalette.bodyText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var bottomNavigation: some View {
        DevWillTechNavigationBar(
            items: StoreTab.allCases.map { DevWillTechNavigationItem(id: $0.rawValue, title: $0.title, systemImage: $0.icon, usesCharacterMark: $0.usesCharacterMark) },
            selection: Binding(
                get: { selectedTab.rawValue },
                set: { selectedTab = StoreTab(rawValue: $0) ?? selectedTab }
            ),
            onSelect: { value in
                guard let tab = StoreTab(rawValue: value) else { return }
                selectedTab = tab
            }
        )
        .padding(.horizontal, 20)
        .padding(.top, 7)
        .padding(.bottom, 10)
        .background(Color.clear)
    }

    private var sortedPatches: [RemotePatch] {
        remoteIntegration.patchesForDisplay.sorted {
            if $0.categorySortOrder != $1.categorySortOrder { return $0.categorySortOrder < $1.categorySortOrder }
            let left = categoryName($0)
            let right = categoryName($1)
            if left != right { return left.localizedStandardCompare(right) == .orderedAscending }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private func categoryName(_ patch: RemotePatch) -> String {
        let raw = patch.category?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let searchable = "\(raw) \(patch.name)".folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        if searchable.contains("lobby") { return "Método Lobby Ativação" }
        if raw.caseInsensitiveCompare("mira") == .orderedSame || raw.isEmpty {
            return "Método 40% Ativação"
        }
        if raw.caseInsensitiveCompare("visual") == .orderedSame { return "Visual" }
        return raw
    }

    private var miraCategoryNames: [String] {
        var seen: Set<String> = []
        return miraPatches.map(categoryName).filter { seen.insert($0).inserted }
    }

    private func categorySection(_ title: String, patches: [RemotePatch]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if title.localizedCaseInsensitiveContains("lobby") {
                PremiumLobbyCategoryHeader(title: title, count: patches.count)
            } else {
                DevWillTechSectionHeader(title: title, count: patches.count)
            }
            ForEach(patches) { patch in patchCard(patch) }
        }
    }

    private func patchCard(_ patch: RemotePatch) -> some View {
        let isActive = remoteIntegration.isPatchActive(patch.id)
        let normalizedStatus = patch.status.lowercased()
        let isAvailable = normalizedStatus == "ativo" || normalizedStatus == "active"
        let cardAccent = isVisualPatch(patch) ? selectedVisualAccent : DevWillTechPalette.accent
        let actionState = patchActionStates[patch.id]
        let isBusy = remoteIntegration.isPatchBusy(patch.id) || actionState != nil
        let categoryConflict = remoteIntegration.activePatchConflict(for: patch)
        let isPermissionLocked = remoteIntegration.permissionDenialMessage(for: patch) != nil && !isActive
        let successGreen = Color(red: 0.30, green: 0.78, blue: 0.49)
        return HStack(alignment: .center, spacing: 9) {
            Button {
                activeSheet = StoreSheet(content: .details(patch))
            } label: {
                HStack(alignment: .center, spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isActive ? cardAccent.opacity(0.18) : DevWillTechPalette.raised)
                            .frame(width: 40, height: 40)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isActive ? cardAccent.opacity(0.72) : .clear, lineWidth: 1)
                            }
                            .shadow(color: isActive && !reduceMotion ? cardAccent.opacity(0.36) : .clear, radius: 11)
                        PatchPreview(
                            url: customVisualMediaEnabled ? patch.previewImageURL : nil,
                            modelURL: customVisualMediaEnabled ? patch.previewModelURL : nil,
                            fallbackSymbol: customVisualMediaEnabled ? patchIcon(for: patch) : "bolt.fill",
                            tint: cardAccent,
                            isAnimating: customVisualMediaEnabled && isActive && isVisualPatch(patch) && !reduceMotion,
                            size: 40
                        )
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(patch.name)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(DevWillTechPalette.textHighlight)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "info.circle")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DevWillTechPalette.muted)
                                .accessibilityHidden(true)
                        }
                        if isAvailable {
                            patchBadge(title: "Seguro", color: Color(red: 0.30, green: 0.78, blue: 0.49), symbol: "checkmark.circle.fill")
                        } else if !isActive {
                            patchBadge(title: "Indisponível", color: DevWillTechPalette.muted, symbol: "lock.fill")
                        }
                        if isActive {
                            patchBadge(title: "Aplicado", color: cardAccent, symbol: "checkmark.circle.fill")
                        }
                        if isPremiumPatch(patch) {
                            Label("PREMIUM PRO", systemImage: "crown.fill")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundStyle(PremiumActivationVisuals.gradient)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background {
                                    Capsule().fill(PremiumActivationVisuals.gradient.opacity(0.12))
                                }
                                .overlay(Capsule().stroke(PremiumActivationVisuals.gradient, lineWidth: 0.8))
                        }
                        if let categoryConflict, !isActive {
                            Label("Indisponível · desative \(categoryConflict)", systemImage: "lock.fill")
                                .font(.system(size: 9, weight: .medium, design: .rounded))
                                .foregroundStyle(DevWillTechPalette.muted)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if isPermissionLocked && !isPremiumPatch(patch) {
                            Label("Exige outra Key", systemImage: "lock.fill")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(DevWillTechPalette.neon)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Detalhes de \(patch.name)")
            .accessibilityHint("Ver detalhes.")
            .layoutPriority(1)

            Group {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .tint(successGreen)
                        .accessibilityLabel(actionState?.title ?? "Operação em andamento")
                } else {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { remoteIntegration.isPatchActive(patch.id) },
                            set: { requestToggle(patch, enabled: $0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(DevWillTechActivationToggleStyle(symbol: isVisualPatch(patch) ? "person.crop.circle.fill" : "scope"))
                    .accessibilityLabel(isActive ? "Desativar \(patch.name)" : "Injetar \(patch.name)")
                    .disabled((!isActive && !isAvailable) || (!isActive && !remoteIntegration.licensed) || (!isActive && categoryConflict != nil))
                }
            }
            .frame(width: 54, height: 48, alignment: .center)
            .accessibilityElement(children: .contain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .center)
        .devWillTechGlass(in: RoundedRectangle(cornerRadius: 19, style: .continuous), fallback: DevWillTechPalette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .stroke(isActive ? AnyShapeStyle(PremiumActivationVisuals.gradient) : AnyShapeStyle(DevWillTechPalette.line), lineWidth: isActive ? 1.5 : 1)
        }
        .shadow(color: isActive && !reduceMotion ? PremiumActivationVisuals.glow.opacity(0.20) : .clear, radius: isActive ? 18 : 0, y: 2)
        .opacity((!isAvailable && !isActive) ? 0.76 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.84), value: isActive)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: isBusy)
    }

    private func patchBadge(title: String, color: Color, symbol: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 8, weight: .bold))
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .fixedSize(horizontal: true, vertical: false)
        }
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.13), in: Capsule())
            .overlay(Capsule().stroke(color.opacity(0.20), lineWidth: 0.7))
    }

    private func statusTitle(for patch: RemotePatch) -> String {
        switch patch.status.lowercased() {
        case "ativo", "active": return "Seguro"
        case "atualizando", "updating", "em atualização", "em_atualizacao": return "Em atualização"
        default: return "Desativado"
        }
    }

    private func statusColor(for patch: RemotePatch) -> Color {
        switch patch.status.lowercased() {
        case "ativo", "active": return Color(red: 0.30, green: 0.78, blue: 0.49)
        case "atualizando", "updating", "em atualização", "em_atualizacao": return Color(red: 0.98, green: 0.66, blue: 0.24)
        default: return Color(red: 0.94, green: 0.35, blue: 0.36)
        }
    }

    private func statusSymbol(for patch: RemotePatch) -> String {
        switch patch.status.lowercased() {
        case "ativo", "active": return "checkmark.circle.fill"
        case "atualizando", "updating", "em atualização", "em_atualizacao": return "arrow.triangle.2.circlepath"
        default: return "xmark.circle.fill"
        }
    }

    private func requestToggle(_ patch: RemotePatch, enabled: Bool) {
        guard !enabled || ["ativo", "active"].contains(patch.status.lowercased()) else { return }
        if enabled, let denial = remoteIntegration.permissionDenialMessage(for: patch) {
            remoteIntegration.errorMessage = denial
            activeSheet = StoreSheet(content: .proActivation(patch))
            return
        }
        if enabled, remoteIntegration.activePatchConflict(for: patch) != nil {
            activeSheet = StoreSheet(content: .result(PatchOperationOutcome(
                patchName: patch.name,
                isSuccess: false,
                isInjection: true,
                message: "Desative o item ativo nesta categoria para continuar."
            )))
            return
        }
        activeSheet = StoreSheet(content: .confirmation(patch, enabled: enabled))
    }

    @MainActor
    private func performToggle(
        _ patch: RemotePatch,
        enabled: Bool,
        password: String? = nil,
        riskConfirmed: Bool = false,
        allowChangedTargets: Bool = false
    ) async {
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78)) {
            patchActionStates[patch.id] = enabled ? .injecting : .restoring
            activeOperation = PatchOperationPresentation(
                patchName: patch.name,
                isInjection: enabled,
                isVisual: isVisualPatch(patch),
                previewImageURL: customVisualMediaEnabled ? patch.previewImageURL : nil,
                previewModelURL: customVisualMediaEnabled ? patch.previewModelURL : nil,
                stage: enabled ? .checkingAccess : .checkingBackup
            )
        }
        defer {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                patchActionStates.removeValue(forKey: patch.id)
                activeOperation = nil
            }
        }
        let result = await remoteIntegration.setPatchEnabled(
            patch,
            enabled: enabled,
            password: password,
            riskConfirmed: riskConfirmed,
            allowChangedTargets: allowChangedTargets,
            progress: { stage in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
                    activeOperation?.stage = stage
                }
            }
        )
        switch result {
        case .completed:
            restorePatch = nil
            if !reduceMotion { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            activeSheet = StoreSheet(content: .result(PatchOperationOutcome(
                patchName: patch.name,
                isSuccess: true,
                isInjection: enabled,
                message: enabled
                    ? "O pacote passou pelas verificações e foi aplicado neste aparelho."
                    : "Os arquivos originais foram restaurados com sucesso."
            )))
        case .requiresRiskConfirmation:
            activeSheet = StoreSheet(content: .confirmation(patch, enabled: true))
        case .requiresPassword:
            passwordValue = ""
            activeSheet = StoreSheet(content: .password(patch))
        case .restoreNeedsConfirmation(let paths):
            restorePatch = patch
            restoreChangedPaths = paths
            showRestoreConfirmation = true
        case .failed(let message):
            if !reduceMotion { UINotificationFeedbackGenerator().notificationOccurred(.error) }
            activeSheet = StoreSheet(content: .result(PatchOperationOutcome(
                patchName: patch.name,
                isSuccess: false,
                isInjection: enabled,
                message: message
            )))
        }
    }

    private func infoRow(symbol: String, title: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DevWillTechPalette.accentSecondary)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DevWillTechPalette.muted)
            Spacer(minLength: 6)
            Text(value)
                .font(monospaced ? .system(size: 11, weight: .medium, design: .monospaced) : .system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(DevWillTechPalette.white)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .padding(.vertical, 14)
    }

    private var iosCompatibilityInfo: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("VERSÕES COMPATÍVEIS")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(2.2)
                .foregroundStyle(DevWillTechPalette.muted)
                .padding(.horizontal, 16)
                .padding(.top, 16)
            VStack(spacing: 0) {
                infoRow(symbol: "checkmark.circle.fill", title: "iOS 17", value: ExploitSupportPolicy.verifiedIOS17Range)
                infoDivider
                infoRow(symbol: "checkmark.circle.fill", title: "iOS 18", value: ExploitSupportPolicy.verifiedIOS18Range)
                infoDivider
                infoRow(
                    symbol: "checkmark.circle.fill",
                    title: "iOS 26",
                    value: "\(ExploitSupportPolicy.verifiedIOS26BadQueryRange) · \(ExploitSupportPolicy.verifiedIOS26WorseQueryRange)"
                )
                infoDivider
                infoRow(symbol: "checkmark.circle.fill", title: "iOS 27", value: ExploitSupportPolicy.verifiedIOS27Range)
            }
            .padding(.horizontal, 16)
            Text("Alguns recursos podem variar conforme a versão do iOS e o aparelho.")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(DevWillTechPalette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
        .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
    }

    private var infoDivider: some View {
        Rectangle().fill(DevWillTechPalette.line).frame(height: 1)
    }

    private func statusNotice(_ message: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(DevWillTechPalette.white)
            Text(message).font(.system(size: 12, weight: .medium)).foregroundStyle(DevWillTechPalette.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
    }

    private func emptyState(symbol: String, title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(DevWillTechPalette.soft)
            Text(title)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(DevWillTechPalette.white)
            Text(message)
                .font(.system(size: 12, weight: .regular))
                .lineSpacing(3)
                .foregroundStyle(DevWillTechPalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
    }

    private func planLicenseSummary(active: Bool, expiresAt: String?) -> String {
        guard active else { return "Não ativa" }
        guard let expiresAt, !expiresAt.isEmpty else { return "Ativa sem vencimento" }
        return "Ativa até \(formattedDate(expiresAt))"
    }

    private func planLicenseRemaining(active: Bool, expiresAt: String?, now: Date) -> String {
        guard active else { return "Não ativa" }
        guard let expiresAt, !expiresAt.isEmpty else { return "Sem vencimento" }
        return remainingLicenseTime(until: expiresAt, now: now)
    }

    private func formattedDate(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "Não informada" }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = fractional.date(from: raw) ?? ISO8601DateFormatter().date(from: raw)
        guard let date else { return raw }
        return DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .short)
    }

    private func formattedDate(_ date: Date?) -> String {
        guard let date else { return "Aguardando" }
        return DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
    }

    private func remainingLicenseTime(until raw: String?, now: Date) -> String {
        guard let raw, !raw.isEmpty else { return "Não informada" }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let expiry = fractional.date(from: raw) ?? ISO8601DateFormatter().date(from: raw) else {
            return "Data indisponível"
        }
        let seconds = max(0, Int(ceil(expiry.timeIntervalSince(now))))
        guard seconds > 0 else { return "Expirada" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        let remainingSeconds = seconds % 60
        if days > 0 {
            return String(format: "%d d %02d:%02d:%02d", days, hours, minutes, remainingSeconds)
        }
        return String(format: "%02d:%02d:%02d", hours, minutes, remainingSeconds)
    }
}

private extension RemoteTutorialVideo {
    var youtubeEmbedURL: URL? {
        guard let host = url.host?.lowercased() else { return nil }
        let isYouTube = host == "youtu.be"
            || host == "youtube.com"
            || host.hasSuffix(".youtube.com")
        guard isYouTube else { return nil }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let pathParts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        let identifier: String?
        if host == "youtu.be" {
            identifier = pathParts.first
        } else if url.path.lowercased() == "/watch" {
            identifier = components?.queryItems?.first(where: { $0.name == "v" })?.value
        } else if ["shorts", "embed", "live"].contains(pathParts.first?.lowercased()) {
            identifier = pathParts.dropFirst().first
        } else {
            identifier = nil
        }
        guard let identifier,
              identifier.count >= 6,
              identifier.count <= 32,
              identifier.unicodeScalars.allSatisfy({
                  CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_"
              }) else { return nil }
        return URL(string: "https://www.youtube-nocookie.com/embed/\(identifier)?playsinline=1&rel=0")
    }
}

private struct TutorialVideoPlayer: View {
    let video: RemoteTutorialVideo

    var body: some View {
        Group {
            if let youtubeURL = video.youtubeEmbedURL {
                YouTubeEmbedView(url: youtubeURL)
            } else {
                VideoPlayer(player: AVPlayer(url: video.url))
            }
        }
    }
}

private struct YouTubeEmbedView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.scrollView.isScrollEnabled = false
        webView.backgroundColor = .black
        webView.isOpaque = false
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}

private struct DevWillTechActivationToggleStyle: ToggleStyle {
    let symbol: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let inactiveGradient = LinearGradient(
            colors: [Color(red: 0.96, green: 0.16, blue: 0.08), Color(red: 1.00, green: 0.43, blue: 0.02), Color(red: 1.00, green: 0.78, blue: 0.02)],
            startPoint: .leading,
            endPoint: .trailing
        )
        let activeGradient = PremiumActivationVisuals.gradient
        let glow = configuration.isOn
            ? PremiumActivationVisuals.glow
            : Color(red: 1.00, green: 0.36, blue: 0.08)
        let gradient = configuration.isOn ? activeGradient : inactiveGradient

        return Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.78)) {
                configuration.isOn.toggle()
            }
        } label: {
            ZStack {
                Capsule()
                    .fill(Color.black.opacity(0.92))
                    .overlay {
                        Capsule().stroke(
                            configuration.isOn ? AnyShapeStyle(PremiumActivationVisuals.gradient) : AnyShapeStyle(glow.opacity(0.38)),
                            lineWidth: 1.2
                        )
                    }
                    .shadow(color: glow.opacity(0.48), radius: 10, y: 0)
                Capsule()
                    .fill(gradient)
                    .padding(3)
                    .overlay(Capsule().stroke(Color.white.opacity(0.28), lineWidth: 0.7).padding(3))
                Circle()
                    .fill(LinearGradient(colors: [Color.white, Color(red: 0.88, green: 0.88, blue: 0.86)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 23, height: 23)
                    .overlay(Circle().stroke(glow.opacity(0.92), lineWidth: 1.3))
                    .overlay {
                        Image(systemName: symbol)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(
                                configuration.isOn
                                    ? AnyShapeStyle(activeGradient)
                                    : AnyShapeStyle(Color(red: 0.72, green: 0.20, blue: 0.03))
                            )
                    }
                    .shadow(color: glow.opacity(0.72), radius: 6)
                    .offset(x: configuration.isOn ? 9 : -9)
            }
            .frame(width: 48, height: 34)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(configuration.isOn ? "Desativar módulo" : "Injetar módulo")
        .accessibilityValue(configuration.isOn ? "Ativado" : "Desativado")
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

private enum PatchActionState: Equatable {
    case injecting
    case restoring

    var title: String {
        switch self {
        case .injecting: return "INJETANDO"
        case .restoring: return "DESATIVANDO"
        }
    }
}

private enum StoreSheetContent {
    case confirmation(RemotePatch, enabled: Bool)
    case proActivation(RemotePatch)
    case details(RemotePatch)
    case result(PatchOperationOutcome)
    case password(RemotePatch)
}

private struct StoreSheet: Identifiable {
    let id = UUID()
    let content: StoreSheetContent
}

private struct PatchOperationOutcome: Identifiable {
    let id = UUID()
    let patchName: String
    let isSuccess: Bool
    let isInjection: Bool
    let message: String
}

private struct PatchOperationPresentation: Identifiable {
    let id = UUID()
    let patchName: String
    let isInjection: Bool
    let isVisual: Bool
    let previewImageURL: URL?
    let previewModelURL: URL?
    var stage: RemotePatchToggleProgress

    var stages: [RemotePatchToggleProgress] {
        isInjection
            ? [.checkingAccess, .downloadingPackage, .verifyingPackage, .preparingPatch, .applyingPatch]
            : [.checkingBackup, .restoringFiles]
    }

    var currentIndex: Int { stages.firstIndex(of: stage) ?? 0 }
}

private struct CrosshairBulletField: View {
    let accent: Color
    let reduceMotion: Bool
    let stageIndex: Int
    @State private var bulletsFalling = false

    private let lanes: [(CGFloat, CGFloat, Double)] = [
        (-112, 0.72, 0.00), (-78, 0.58, 0.16), (-45, 0.86, 0.32),
        (-8, 0.62, 0.48), (28, 0.82, 0.12), (63, 0.56, 0.38),
        (98, 0.76, 0.56), (122, 0.50, 0.24)
    ]

    var body: some View {
        ZStack {
            CrosshairReticle(accent: accent, pulse: !reduceMotion)
            ForEach(Array(lanes.enumerated()), id: \.offset) { index, lane in
                Capsule(style: .continuous)
                    .fill(index == stageIndex % lanes.count ? accent : accent.opacity(0.62))
                    .frame(width: 3, height: 13)
                    .shadow(color: accent.opacity(0.75), radius: 5)
                    .offset(x: lane.0, y: bulletsFalling ? 132 : -132)
                    .opacity(reduceMotion ? 0.4 : 0.9)
                    .animation(
                        reduceMotion
                            ? nil
                            : .linear(duration: 1.05 + lane.1 * 0.45)
                                .repeatForever(autoreverses: false)
                                .delay(lane.2),
                        value: bulletsFalling
                    )
            }
        }
        .frame(width: 270, height: 205)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            bulletsFalling = true
        }
        .onChange(of: stageIndex) { _ in
            guard !reduceMotion else { return }
            bulletsFalling = false
            DispatchQueue.main.async { bulletsFalling = true }
        }
    }
}

private struct CrosshairReticle: View {
    let accent: Color
    let pulse: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(accent.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                .frame(width: 150, height: 150)
            Circle()
                .stroke(accent.opacity(0.42), lineWidth: 1.5)
                .frame(width: 88, height: 88)
                .scaleEffect(pulse ? 1.08 : 1)
                .animation(.easeInOut(duration: 1.15).repeatForever(autoreverses: true), value: pulse)
            ForEach(0..<4, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent)
                    .frame(width: 28, height: 2)
                    .offset(x: index == 0 ? -57 : index == 1 ? 57 : 0,
                            y: index == 2 ? -57 : index == 3 ? 57 : 0)
                    .rotationEffect(index > 1 ? .degrees(90) : .zero)
            }
            Circle().fill(accent).frame(width: 5, height: 5).shadow(color: accent, radius: 8)
        }
        .accessibilityHidden(true)
    }
}

private struct PatchOperationOverlay: View {
    let operation: PatchOperationPresentation
    let reduceMotion: Bool
    @State private var isRotating = false
    @State private var isPulsing = false
    private var accent: Color { DevWillTechPalette.accent }

    var body: some View {
        ZStack {
            DevWillTechPalette.background.opacity(0.92).ignoresSafeArea()
            Rectangle().fill(.ultraThinMaterial).opacity(0.20).ignoresSafeArea()
            VStack(spacing: 20) {
                Text(operation.isInjection ? "Injetando" : "Desativando")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                ZStack {
                    CrosshairBulletField(accent: accent, reduceMotion: reduceMotion, stageIndex: operation.currentIndex)
                    Circle().fill(accent.opacity(isPulsing ? 0.16 : 0.08)).frame(width: 126, height: 126)
                    Circle().stroke(accent.opacity(0.45), lineWidth: 2).frame(width: 100, height: 100)
                    Circle().trim(from: 0.08, to: 0.74)
                        .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 100, height: 100)
                        .rotationEffect(.degrees(isRotating ? 360 : 0))
                    if operation.isVisual {
                        PatchPreview(
                            url: operation.previewImageURL,
                            modelURL: operation.previewModelURL,
                            fallbackSymbol: operation.previewImageURL == nil && operation.previewModelURL == nil ? "bolt.fill" : "person.crop.circle.fill",
                            tint: accent,
                            isAnimating: operation.isInjection && !reduceMotion,
                            size: 68
                        )
                    } else {
                        Image(systemName: "scope")
                            .font(.system(size: 27, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                }
                .frame(height: 160)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) { isRotating = true }
                    withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { isPulsing = true }
                }
            }
            .padding(28)
            .frame(maxWidth: 340)
            .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(accent.opacity(0.28), lineWidth: 1))
            .shadow(color: accent.opacity(0.14), radius: 32, y: 8)
            .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: .all)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(operation.isInjection ? "Injetando" : "Desativando")
        .zIndex(20)
    }
}
private struct PatchConfirmationSheet: View {
    let patch: RemotePatch
    let isInjection: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    private var accent: Color {
        patch.risk && isInjection ? .orange : (isInjection ? DevWillTechDesign.gold : DevWillTechDesign.secondaryText)
    }

    var body: some View {
        VStack(spacing: 15) {
            Capsule()
                .fill(DevWillTechPalette.muted.opacity(0.42))
                .frame(width: 38, height: 4)
                .padding(.top, 5)
            Image(systemName: isInjection ? "bolt.circle.fill" : "power.circle.fill")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 72, height: 72)
                .background(accent.opacity(0.12), in: Circle())
                .overlay(Circle().stroke(accent.opacity(0.30), lineWidth: 1))
                .shadow(color: accent.opacity(0.15), radius: 14)
            VStack(spacing: 6) {
                Text(isInjection ? "Injetar?" : "Desativar?")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.white)
                Text(patch.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.soft)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            DevWillTechPrimaryButton(
                title: isInjection ? "Injetar" : "Desativar",
                systemImage: isInjection ? "bolt.fill" : "power",
                tint: accent,
                action: onConfirm
            )
            DevWillTechSecondaryButton(title: "Cancelar", action: onCancel)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 13)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DevWillTechPalette.background.ignoresSafeArea())
        .presentationDetents([.height(360)])
        .presentationDragIndicator(.hidden)
    }
}

private struct ProActivationSheet: View {
    let patchName: String
    @Binding var key: String
    let isLoading: Bool
    let errorMessage: String?
    let onCancel: () -> Void
    let onActivate: () -> Void

    var body: some View {
        VStack(spacing: 15) {
            Capsule().fill(DevWillTechPalette.muted.opacity(0.42)).frame(width: 38, height: 4).padding(.top, 5)
            Image(systemName: "crown.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(DevWillTechPalette.neon)
                .frame(width: 66, height: 66)
                .background(DevWillTechPalette.neon.opacity(0.12), in: Circle())
            VStack(spacing: 6) {
                Text("Este módulo exige PRO")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.white)
                Text("Adicione uma key PRO para liberar este módulo. Sua licença BASIC continua ativa para os recursos básicos.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DevWillTechPalette.soft)
                    .multilineTextAlignment(.center)
                Text(patchName)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.accentSecondary)
            }
            SecureField("Digite ou cole sua Key", text: $key)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.go)
                .onSubmit(onActivate)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .padding(12)
                .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            if let errorMessage, !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(red: 0.94, green: 0.35, blue: 0.36))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            DevWillTechPrimaryButton(title: isLoading ? "Validando no servidor…" : "Validar e continuar", systemImage: "checkmark.shield.fill", action: onActivate)
                .disabled(isLoading || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            DevWillTechSecondaryButton(title: "Agora não", action: onCancel)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 13)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DevWillTechPalette.background.ignoresSafeArea())
        .presentationDetents([.height(470)])
        .presentationDragIndicator(.hidden)
    }
}

private struct PatchDetailsSheet: View {
    let patch: RemotePatch
    let showsCustomMedia: Bool
    let category: String
    let statusTitle: String
    let statusColor: Color
    let isActive: Bool
    let onClose: () -> Void

    private var isVisualPatchForDetails: Bool {
        let module = patch.module?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if ["visual", "visuais", "skin", "skins"].contains(module) { return true }
        if ["mira", "injector", "injetor"].contains(module) { return false }
        let category = category.lowercased()
        let name = patch.name.lowercased()
        return category.contains("visual") || category.contains("skin") || category == "global"
            || name.contains("visual") || name.contains("skin")
    }

    private var previewSymbol: String {
        let module = patch.module?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if ["visual", "visuais", "skin", "skins"].contains(module) { return "person.crop.circle.fill" }
        if ["mira", "injector", "injetor"].contains(module) { return "scope" }
        let category = category.lowercased()
        let name = patch.name.lowercased()
        let isVisual = category.contains("visual") || category.contains("skin") || category == "global"
            || name.contains("visual") || name.contains("skin")
        return isVisual ? "person.crop.circle.fill" : "scope"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 17) {
                Capsule().fill(DevWillTechPalette.muted.opacity(0.42)).frame(width: 38, height: 4).frame(maxWidth: .infinity).padding(.top, 9)
                HStack(spacing: 13) {
                    PatchPreview(
                        url: showsCustomMedia ? patch.previewImageURL : nil,
                        modelURL: showsCustomMedia ? patch.previewModelURL : nil,
                        fallbackSymbol: showsCustomMedia ? previewSymbol : "bolt.fill",
                        tint: DevWillTechPalette.accent,
                        isAnimating: showsCustomMedia && isActive && isVisualPatchForDetails,
                        size: 54
                    )
                    VStack(alignment: .leading, spacing: 5) {
                        Text(patch.name)
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(DevWillTechPalette.textHighlight)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(category.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(DevWillTechPalette.muted)
                    }
                }
                HStack(spacing: 7) {
                    detailBadge(statusTitle, color: statusColor)
                    if isActive { detailBadge("Injetado", color: Color(red: 0.30, green: 0.78, blue: 0.49)) }
                }
                DevWillTechGlassCard(padding: 15) {
                    VStack(alignment: .leading, spacing: 12) {
                        detailRow("Versão", value: (patch.version?.isEmpty == false ? patch.version! : "Não informada"))
                        Rectangle().fill(DevWillTechPalette.line).frame(height: 1)
                        detailRow("Status do arquivo", value: statusTitle)
                    }
                }
                Text("DESCRIÇÃO")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(DevWillTechPalette.muted)
                Text((patch.description?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? patch.description! : "Nenhuma descrição foi adicionada.")
                    .font(.system(size: 13, weight: .regular))
                    .lineSpacing(4)
                    .foregroundStyle(DevWillTechPalette.soft)
                    .fixedSize(horizontal: false, vertical: true)
                DevWillTechPrimaryButton(title: "Fechar detalhes", action: onClose)
                .padding(.top, 2)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
        .background(DevWillTechPalette.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    private func detailBadge(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(color.opacity(0.13), in: Capsule())
    }

    private func detailRow(_ title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title).foregroundStyle(DevWillTechPalette.muted)
            Spacer(minLength: 5)
            Text(value).foregroundStyle(DevWillTechPalette.white).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
    }
}

private struct PatchOperationResultSheet: View {
    let result: PatchOperationOutcome
    let onClose: () -> Void
    let onRefresh: () -> Void

    private var accent: Color {
        result.isSuccess ? Color(red: 0.30, green: 0.78, blue: 0.49) : Color(red: 0.94, green: 0.35, blue: 0.36)
    }

    private var title: String {
        if !result.isSuccess { return "Não foi possível concluir" }
        return result.isInjection ? "Injetado" : "Desativado"
    }

    var body: some View {
        VStack(spacing: 15) {
            Capsule().fill(DevWillTechPalette.muted.opacity(0.42)).frame(width: 38, height: 4).padding(.top, 5)
            Image(systemName: result.isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 78, height: 78)
                .background(accent.opacity(0.12), in: Circle())
            VStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.white)
                    .multilineTextAlignment(.center)
                Text(result.patchName)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.soft)
                    .multilineTextAlignment(.center)
            }
            if !result.isSuccess {
                Text("Não foi possível concluir. Tente novamente.")
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.muted)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            if result.isSuccess {
                Button(action: onClose) {
                    Text("Concluído")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 49)
                        .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            } else {
                Button(action: onRefresh) {
                    Label("Atualizar", systemImage: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 49)
                        .background(DevWillTechPalette.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                Button("Fechar", action: onClose)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.muted)
                    .frame(height: 25)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DevWillTechPalette.background.ignoresSafeArea())
        .presentationDetents([.height(result.isSuccess ? 360 : 400)])
        .presentationDragIndicator(.hidden)
    }
}

private struct PatchSkeletonCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShimmering = false

    var body: some View {
        HStack(spacing: 11) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DevWillTechPalette.raised)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 5).fill(DevWillTechPalette.raised).frame(width: 130, height: 13)
                HStack(spacing: 6) {
                    Capsule().fill(DevWillTechPalette.raised).frame(width: 72, height: 20)
                    Capsule().fill(DevWillTechPalette.raised).frame(width: 54, height: 20)
                }
            }
            Spacer()
            Capsule().fill(DevWillTechPalette.raised).frame(width: 48, height: 30)
        }
        .padding(14)
        .frame(minHeight: 80)
        .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .fill(LinearGradient(colors: [.clear, DevWillTechPalette.white.opacity(isShimmering ? 0.045 : 0.015), .clear], startPoint: .leading, endPoint: .trailing))
                .allowsHitTesting(false)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { isShimmering = true }
        }
        .accessibilityHidden(true)
    }
}

private struct AmbientMotionBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAnimating = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                DevWillTechPalette.background
                Circle()
                    .fill(RadialGradient(
                        colors: [DevWillTechPalette.accentSecondary.opacity(0.18), DevWillTechPalette.accent.opacity(0.025), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 210
                    ))
                    .frame(width: 420, height: 420)
                    .offset(
                        x: (isAnimating ? 0.28 : -0.28) * geometry.size.width,
                        y: (isAnimating ? -0.24 : -0.38) * geometry.size.height
                    )
                Circle()
                    .fill(RadialGradient(
                        colors: [DevWillTechPalette.accent.opacity(0.10), DevWillTechPalette.accentSecondary.opacity(0.018), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 180
                    ))
                    .frame(width: 360, height: 360)
                    .offset(
                        x: (isAnimating ? -0.30 : 0.32) * geometry.size.width,
                        y: (isAnimating ? 0.38 : 0.18) * geometry.size.height
                    )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 13).repeatForever(autoreverses: true)) {
                    isAnimating = true
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private enum AccessGateKind {
    case configuration, connection, maintenance, offline, updating, oldVersion, banned
    case keyMissing, keyRevoked, keyExpired, keyDisabled, invalidKey, deviceLimit, deviceMismatch

    var symbol: String {
        switch self {
        case .configuration: return "gearshape.2.fill"
        case .connection: return "wifi.slash"
        case .maintenance: return "wrench.and.screwdriver.fill"
        case .offline: return "power"
        case .updating: return "arrow.triangle.2.circlepath"
        case .oldVersion: return "arrow.down.app.fill"
        case .banned: return "iphone.slash"
        case .keyMissing: return "key.slash.fill"
        case .keyRevoked: return "xmark.shield.fill"
        case .keyExpired: return "calendar.badge.exclamationmark"
        case .keyDisabled: return "pause.circle.fill"
        case .invalidKey: return "key.fill"
        case .deviceLimit: return "iphone.gen3.radiowaves.left.and.right"
        case .deviceMismatch: return "iphone.and.arrow.forward"
        }
    }

    var title: String {
        switch self {
        case .configuration: return "Serviço não configurado"
        case .connection: return "Sem conexão com o serviço"
        case .maintenance: return "Estamos em manutenção"
        case .offline: return "Serviço temporariamente desligado"
        case .updating: return "Serviço em atualização"
        case .oldVersion: return "Atualize o aplicativo"
        case .banned: return "Dispositivo bloqueado"
        case .keyMissing: return "Key não encontrada"
        case .keyRevoked: return "Acesso revogado"
        case .keyExpired: return "Key expirada"
        case .keyDisabled: return "Key desativada"
        case .invalidKey: return "Não foi possível validar a key"
        case .deviceLimit: return "Limite de aparelhos atingido"
        case .deviceMismatch: return "Key vinculada a outro aparelho"
        }
    }

    var requiresNewKey: Bool {
        switch self {
        case .keyMissing, .keyRevoked, .keyExpired, .keyDisabled, .invalidKey, .deviceLimit, .deviceMismatch: return true
        default: return false
        }
    }

    @MainActor
    func message(service: RemoteIntegration) -> String {
        switch self {
        case .configuration:
            return service.gateMessage ?? "Não foi possível configurar o serviço de licenças nesta versão do app."
        case .connection:
            return service.errorMessage ?? "Verifique sua conexão e tente novamente."
        case .maintenance:
            return service.gateMessage ?? "A equipe está realizando uma manutenção. Tente novamente mais tarde."
        case .offline:
            return service.gateMessage ?? "O serviço está temporariamente pausado."
        case .updating:
            return service.gateMessage ?? "Estamos atualizando o serviço. Tente novamente em alguns minutos."
        case .oldVersion:
            return service.gateMessage ?? "Instale a versão mais recente para continuar."
        case .banned:
            return service.gateMessage ?? "Este aparelho foi bloqueado pelo administrador."
        case .keyMissing:
            return "Esta key não existe ou foi excluída. Confira o código ou solicite uma nova key ao administrador."
        case .keyRevoked:
            return "O acesso desta key foi revogado. Solicite uma nova licença ao administrador."
        case .keyExpired:
            return "O período desta key terminou. Solicite uma nova licença para continuar."
        case .keyDisabled:
            return "O administrador desativou esta licença."
        case .invalidKey:
            return service.errorMessage ?? "Confira todos os caracteres da key e tente novamente."
        case .deviceLimit:
            return "Esta key já alcançou o limite de aparelhos permitido. Peça ao administrador para liberar um vínculo ou use outra key."
        case .deviceMismatch:
            return "Esta key está vinculada a outro aparelho. Fale com o administrador para revisar o vínculo."
        }
    }
}

private struct AccessStatusView: View {
    let state: AccessGateKind
    @ObservedObject var service: RemoteIntegration
    let onRetry: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 13) {
                    Image(systemName: "scope")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundStyle(DevWillTechPalette.accent)
                        .frame(width: 52, height: 52)
                        .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("TROPA MASTER")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(DevWillTechPalette.accent)
                            .shadow(color: DevWillTechPalette.accent.opacity(0.42), radius: 8)
                        Text("TROPA MASTER")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .tracking(1.8)
                            .foregroundStyle(DevWillTechPalette.neon)
                        Text("STATUS DO ACESSO")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .tracking(2.2)
                            .foregroundStyle(DevWillTechPalette.muted)
                    }
                }
                .padding(.top, 34)

                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: state.symbol)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(DevWillTechPalette.white)
                        .frame(width: 58, height: 58)
                        .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    VStack(alignment: .leading, spacing: 9) {
                        Text(state.title)
                            .font(.system(size: 27, weight: .bold, design: .rounded))
                            .tracking(-0.7)
                            .foregroundStyle(DevWillTechPalette.white)
                        Text(state.message(service: service))
                            .font(.system(size: 14, weight: .regular))
                            .lineSpacing(4)
                            .foregroundStyle(DevWillTechPalette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !service.maskedLicenseKey.isEmpty && service.maskedLicenseKey != "—" {
                        Text(service.maskedLicenseKey)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(DevWillTechPalette.soft)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(DevWillTechPalette.raised, in: Capsule())
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))

                if state.requiresNewKey {
                    Button {
                        service.prepareForKeyEntry()
                    } label: {
                        HStack(spacing: 9) {
                            Text("Inserir outra key")
                            Image(systemName: "arrow.right")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(DevWillTechPalette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                } else {
                    Button(action: onRetry) {
                        HStack(spacing: 9) {
                            if service.isLoading { ProgressView().tint(DevWillTechPalette.background) }
                            Text("Tentar novamente")
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(DevWillTechPalette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .disabled(service.isLoading)
                }

                PremiumCreditsLabel()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 23)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct DevWillTechKeyEntryView: View {
    @ObservedObject var service: RemoteIntegration
    let onRestore: (RemotePatch) -> Void

    var body: some View {
        ZStack {
            ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 25) {
                HStack(spacing: 13) {
                    Image(systemName: "scope")
                        .font(.system(size: 27, weight: .semibold))
                        .foregroundStyle(DevWillTechPalette.accent)
                        .frame(width: 54, height: 54)
                        .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("TROPA MASTER")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .foregroundStyle(DevWillTechPalette.accent)
                            .shadow(color: DevWillTechPalette.accent.opacity(0.42), radius: 8)
                        Text("TROPA MASTER")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .tracking(2.5)
                            .foregroundStyle(DevWillTechPalette.neon)
                    }
                }
                .padding(.top, 34)

                VStack(alignment: .leading, spacing: 8) {
                    Text("ELEVE SUA MIRA, REDEFINA SEU VISUAL, DOMINE O CENÁRIO.")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .tracking(-1.1)
                        .foregroundStyle(DevWillTechPalette.accent)
                        .shadow(color: DevWillTechPalette.accent.opacity(0.28), radius: 12)
                    Text("Use a chave fornecida pelo administrador para vincular este aparelho.")
                        .font(.system(size: 13, weight: .regular))
                        .lineSpacing(4)
                        .foregroundStyle(DevWillTechPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 14)

                VStack(alignment: .leading, spacing: 10) {
                    Text("ATIVAÇÃO DE LICENÇA")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(DevWillTechPalette.accent)
                    Text("A chave é validada pelo serviço oficial. A chave não é guardada no aparelho; o token de ativação fica protegido no Keychain e as permissões vêm do servidor.")
                        .font(.system(size: 11, weight: .medium))
                        .lineSpacing(3)
                        .foregroundStyle(DevWillTechPalette.muted)
                    Text("CHAVE DE ACESSO")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(DevWillTechPalette.muted)
                    HStack(spacing: 11) {
                        Image(systemName: "key.horizontal.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DevWillTechPalette.soft)
                        TextField("Cole ou digite sua key", text: $service.licenseKey)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .submitLabel(.go)
                            .onSubmit { Task { await service.activateOrValidate(key: service.licenseKey) } }
                            .foregroundStyle(DevWillTechPalette.white)
                    }
                    .padding(.horizontal, 15)
                    .frame(height: 57)
                    .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))

                    if let message = service.errorMessage ?? service.gateMessage, !message.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 12))
                            Text(message)
                                .font(.system(size: 12, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(DevWillTechPalette.soft)
                        .padding(.top, 4)
                    }

                    if !service.licenseIntegrationReady {
                        Text("O serviço de licenças não está configurado nesta versão do app.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(DevWillTechPalette.muted)
                            .padding(.top, 5)
                    }
                }
                .padding(17)
                .background(DevWillTechPalette.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 21, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))

                Button {
                    Task { await service.activateOrValidate(key: service.licenseKey) }
                } label: {
                    HStack(spacing: 9) {
                        if service.isLoading {
                            ProgressView().tint(DevWillTechPalette.background)
                        } else {
                            Text("Validar e continuar")
                            Image(systemName: "arrow.right")
                                .font(.system(size: 13, weight: .semibold))
                        }
                    }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.onAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(DevWillTechPalette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .disabled(service.isLoading || !service.licenseIntegrationReady || service.licenseKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(service.isLoading || !service.licenseIntegrationReady ? 0.65 : 1)

                if !service.recoveryPatches.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.uturn.backward.circle.fill")
                            Text("ITENS ATIVOS")
                                .tracking(1.8)
                        }
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.soft)
                        Text("Desative um item ativo para restaurar o estado anterior.")
                            .font(.system(size: 11, weight: .regular))
                            .lineSpacing(3)
                            .foregroundStyle(DevWillTechPalette.muted)
                        ForEach(service.recoveryPatches) { patch in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(patch.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(DevWillTechPalette.white)
                                    Text("Ativo neste aparelho").font(.system(size: 10, weight: .medium)).foregroundStyle(DevWillTechPalette.muted)
                                }
                                Spacer()
                                Toggle(
                                    "",
                                    isOn: Binding(
                                        get: { service.isPatchActive(patch.id) },
                                        set: { if !$0 { onRestore(patch) } }
                                    )
                                )
                                .labelsHidden()
                                .toggleStyle(SwitchToggleStyle(tint: DevWillTechPalette.white))
                                .disabled(service.isPatchBusy(patch.id))
                            }
                            .padding(.vertical, 8)
                        }
                    }
                    .padding(16)
                    .background(DevWillTechPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(DevWillTechPalette.line, lineWidth: 1))
                }

                PremiumCreditsLabel()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 23)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct PremiumCreditsLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmerActive = false
    private let title = "DESENVOLVIDO POR EQUIPE MASTER"

    var body: some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .tracking(1.8)
            .foregroundStyle(
                LinearGradient(
                    colors: [Color(red: 1.00, green: 0.79, blue: 0.22), Color(red: 0.97, green: 0.37, blue: 0.18), Color(red: 1.00, green: 0.79, blue: 0.22)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .overlay {
                GeometryReader { geometry in
                    if !reduceMotion {
                        LinearGradient(
                            colors: [.clear, Color.white.opacity(0.52), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: max(36, geometry.size.width * 0.18))
                        .rotationEffect(.degrees(14))
                        .offset(x: shimmerActive ? geometry.size.width : -geometry.size.width)
                        .mask {
                            Text(title)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .tracking(1.8)
                        }
                        .onAppear(perform: startShimmer)
                    }
                }
                .clipped()
                .allowsHitTesting(false)
            }
            .shadow(color: Color(red: 0.98, green: 0.48, blue: 0.14).opacity(0.24), radius: 5)
            .onChange(of: reduceMotion) { shouldReduceMotion in
                if shouldReduceMotion {
                    shimmerActive = false
                } else {
                    startShimmer()
                }
            }
    }

    private func startShimmer() {
        guard !reduceMotion else { return }
        shimmerActive = false
        withAnimation(.linear(duration: 1.35).delay(1.8).repeatForever(autoreverses: false)) {
            shimmerActive = true
        }
    }
}

private struct FallingGoldenCloudParticle {
    let x: CGFloat
    let delay: Double
    let size: CGFloat
    let drift: CGFloat
}

private struct FallingGoldenClouds: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let tint: Color
    let scale: CGFloat
    let style: StoreCloudStyle

    private let particles: [FallingGoldenCloudParticle] = Self.makeParticles()

    private static func makeParticles() -> [FallingGoldenCloudParticle] {
        var result: [FallingGoldenCloudParticle] = []
        result.reserveCapacity(20)

        for index in 0..<20 {
            let x: CGFloat = CGFloat((index * 43) % 100) / CGFloat(100)
            let delay: Double = Double((index * 17) % 90) / 10.0
            let size: CGFloat = CGFloat(13 + (index % 5) * 4)
            let drift: CGFloat = CGFloat((index % 7) - 3) * CGFloat(15)

            result.append(
                FallingGoldenCloudParticle(
                    x: x,
                    delay: delay,
                    size: size,
                    drift: drift
                )
            )
        }

        return result
    }

    var body: some View {
        GeometryReader { proxy in
            TimelineView(
                .animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || scenePhase != .active)
            ) { timeline in
                FallingGoldenCloudCanvas(
                    elapsed: timeline.date.timeIntervalSinceReferenceDate,
                    particles: particles,
                    tint: tint,
                    scale: scale,
                    style: style
                )
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct FallingGoldenCloudCanvas: View {
    let elapsed: TimeInterval
    let particles: [FallingGoldenCloudParticle]
    let tint: Color
    let scale: CGFloat
    let style: StoreCloudStyle

    var body: some View {
        Canvas { context, size in
            for particle in particles {
                let progress = (elapsed / 8.5 + particle.delay / 8.5).truncatingRemainder(dividingBy: 1)
                let y = progress * size.height
                let x = particle.x * size.width + sin(progress * .pi * 2) * particle.drift
                let widthFactor: CGFloat
                let heightFactor: CGFloat
                let glowFactor: CGFloat
                switch style {
                case .nebula:
                    widthFactor = 1.85; heightFactor = 1.05; glowFactor = 0.20
                case .aurora:
                    widthFactor = 3.00; heightFactor = 0.58; glowFactor = 0.12
                case .ember:
                    widthFactor = 1.55; heightFactor = 1.32; glowFactor = 0.10
                }
                let width = particle.size * scale * widthFactor
                let height = particle.size * scale * heightFactor
                let rect = CGRect(x: x, y: y, width: width, height: height)
                let center = CGPoint(x: rect.midX, y: rect.midY)
                var cloud = Path()
                switch style {
                case .nebula:
                    cloud.addEllipse(in: CGRect(x: rect.minX, y: rect.minY + height * 0.24, width: width * 0.58, height: height * 0.72))
                    cloud.addEllipse(in: CGRect(x: rect.minX + width * 0.22, y: rect.minY, width: width * 0.55, height: height))
                    cloud.addEllipse(in: CGRect(x: rect.minX + width * 0.48, y: rect.minY + height * 0.20, width: width * 0.52, height: height * 0.76))
                case .aurora:
                    cloud.addEllipse(in: CGRect(x: rect.minX, y: rect.minY + height * 0.18, width: width, height: height * 0.70))
                    cloud.addEllipse(in: CGRect(x: rect.minX + width * 0.16, y: rect.minY, width: width * 0.66, height: height))
                case .ember:
                    cloud.addEllipse(in: CGRect(x: rect.minX + width * 0.12, y: rect.minY + height * 0.2, width: width * 0.76, height: height * 0.72))
                    cloud.addEllipse(in: CGRect(x: rect.minX + width * 0.28, y: rect.minY, width: width * 0.42, height: height))
                }
                let gradient = Gradient(colors: [Color.white.opacity(0.28), tint.opacity(0.78), tint.opacity(0.28), tint.opacity(0.02)])
                let shading = GraphicsContext.Shading.radialGradient(
                    gradient,
                    center: center,
                    startRadius: 0,
                    endRadius: max(width, height) * 0.72
                )
                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: max(2, height * glowFactor)))
                    layer.fill(cloud, with: shading)
                }
                let core = CGRect(x: center.x - width * 0.13, y: center.y - height * 0.12, width: width * 0.26, height: height * 0.24)
                let highlight = GraphicsContext.Shading.radialGradient(
                    Gradient(colors: [Color.white.opacity(style == .ember ? 0.30 : 0.17), tint.opacity(0)]),
                    center: center,
                    startRadius: 0,
                    endRadius: max(width, height) * 0.24
                )
                context.fill(Path(ellipseIn: core), with: highlight)
            }
        }
    }
}
private struct DevWillTechBrandMark: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(DevWillTechPalette.raised)
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .stroke(DevWillTechPalette.line, lineWidth: 1)
            Image(systemName: "bolt.fill")
                .font(.system(size: size * 0.39, weight: .bold))
                .foregroundStyle(DevWillTechPalette.accent)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Marca Tropa Master")
    }
}

private struct PatchPasswordSheet: View {
    let patchName: String
    @Binding var password: String
    let onCancel: () -> Void
    let onUnlock: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("Este pacote está protegido por senha.")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(DevWillTechPalette.white)
                Text(patchName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DevWillTechPalette.muted)
                SecureField("Senha do pacote", text: $password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .padding(14)
                    .background(DevWillTechPalette.raised, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                Button(action: onUnlock) {
                    Text("Desbloquear e continuar")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(DevWillTechPalette.onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(DevWillTechPalette.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(password.isEmpty)
                Spacer(minLength: 0)
            }
            .padding(20)
            .background(DevWillTechPalette.background.ignoresSafeArea())
            .navigationTitle("Desbloquear pacote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", action: onCancel).foregroundStyle(DevWillTechPalette.soft)
                }
            }
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true } }
        }
    }
}
