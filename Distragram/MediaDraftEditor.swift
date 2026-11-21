import SwiftUI
import PhotosUI
import CoreImage
import CoreImage.CIFilterBuiltins
import UniformTypeIdentifiers
import AVKit
import WebKit

struct MediaDraftEditor: View {
    enum Destination: String, Identifiable {
        case post, story
        var id: Self { self }
    }

    let destination: Destination
    let store: WKWebsiteDataStore
    @Binding var storyPairingCode: String
    @State private var showingStoryPublisher = false
    @State private var storyPublished = false
    @State private var storyOperation = UUID()
    @Environment(\.dismiss) private var dismiss
    @State private var selection: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var video: DraftVideo?
    @State private var edits = PhotoEdits()
    @State private var showOriginal = false
    @State private var drawing = false
    @State private var stroke = [CGPoint]()
    @State private var ink = PhotoEdits.Ink.white
    @State private var videoCrop = PhotoEdits.Crop.original
    @GestureState private var magnification = 1.0
    @State private var output: URL?
    @State private var composing = false
    @State private var loading = false
    @State private var exporting = false
    @State private var choosingAudio = false
    @State private var error: String?
    @State private var audio: URL?
    @State private var trimStart = 0.0
    @State private var trimEnd = 1.0
    @State private var musicStart = 0.0
    @State private var originalVolume = 1.0
    @State private var musicVolume = 0.7

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if loading { ProgressView("Loading media…") }
                    if let image { photoTools(image) }
                    if let video { videoTools(video) }
                    PhotosPicker(selection: $selection, matching: .any(of: [.images, .videos])) {
                        Label(image == nil && video == nil ? "Choose photo or video" : "Choose different media", systemImage: "photo.on.rectangle")
                    }
                    if let output {
                        ShareLink(item: output) { Label("Save or export", systemImage: "square.and.arrow.up") }
                        if destination == .post {
                            if #available(iOS 18.4, *) {
                                Button("Continue to post") { composing = true }.buttonStyle(.borderedProminent)
                            } else {
                                Text("Save the edited file, then choose it in the web editor.")
                                    .font(.footnote).foregroundStyle(.secondary)
                                Button("Open web editor") { composing = true }.buttonStyle(.bordered)
                            }
                        } else if storyPublished {
                            Label("Story published", systemImage: "checkmark.circle")
                        } else {
                            Button("Publish Story") { showingStoryPublisher = true }.buttonStyle(.borderedProminent)
                        }
                    } else if image != nil || video != nil {
                        Button {
                            Task { await prepare() }
                        } label: {
                            if exporting { ProgressView() }
                            else { Text(destination == .post ? "Prepare post" : "Prepare story") }
                        }.buttonStyle(.borderedProminent).disabled(exporting)
                    }
                    if destination == .story {
                        Text("Publish through the Distragram Mac companion, or export the draft to your iPhone.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding().disabled(loading || exporting)
            }
            .navigationTitle(destination == .post ? "Edit post" : "Edit story")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Close") {
                    clearOutput()
                    Self.remove(audio)
                    video?.player.pause()
                    Self.remove(video?.url)
                    dismiss()
                }.disabled(exporting)
            }
            .interactiveDismissDisabled()
            .task(id: selection) { await loadSelection() }
            .onChange(of: edits) { _, _ in clearOutput() }
            .onChange(of: videoCrop) { _, _ in clearOutput() }
            .onChange(of: trimStart) { _, _ in clearOutput() }
            .onChange(of: trimEnd) { _, _ in clearOutput() }
            .onChange(of: musicStart) { _, _ in clearOutput() }
            .onChange(of: originalVolume) { _, _ in clearOutput() }
            .onChange(of: musicVolume) { _, _ in clearOutput() }
            .fullScreenCover(isPresented: $composing) {
                if #available(iOS 18.4, *) { PostEditor(store: store, preparedMedia: output) }
                else { PostEditor(store: store) }
            }
            .sheet(isPresented: $showingStoryPublisher) {
                if let output {
                    StoryPublishSheet(media: output, operation: storyOperation, pairingCode: $storyPairingCode) { storyPublished = true }
                }
            }
            .fileImporter(isPresented: $choosingAudio, allowedContentTypes: [.audio]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let copy = Self.temporaryURL(extension: url.pathExtension)
                    try FileManager.default.copyItem(at: url, to: copy)
                    Self.remove(audio)
                    audio = copy
                    musicStart = 0
                    clearOutput()
                } catch { self.error = "The audio file couldn’t be imported." }
            }
            .alert("Editor", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    private func photoTools(_ image: UIImage) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            var previewEdits = edits
            let _ = previewEdits.zoom = min(3, max(1, edits.zoom * magnification))
            if let preview = showOriginal ? image : previewEdits.render(image, maxSide: 560) {
                photoCanvas(preview)
            }
            HStack {
                Toggle("Original", isOn: $showOriginal).toggleStyle(.button)
                Spacer()
                Button("Rotate", systemImage: "rotate.right") { edits.turns = (edits.turns + 1) % 4 }
                    .labelStyle(.iconOnly)
                Button("Reset") { edits = PhotoEdits(crop: destination == .story ? .story : .original) }
            }.buttonStyle(.bordered)
            HStack {
                Toggle("Draw", isOn: $drawing).toggleStyle(.button)
                if drawing {
                    Picker("Ink", selection: $ink) {
                        ForEach(PhotoEdits.Ink.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Button("Undo stroke", systemImage: "arrow.uturn.backward") {
                        edits.strokes.removeLast()
                    }.disabled(edits.strokes.isEmpty)
                }
            }
            .onChange(of: drawing) { _, enabled in
                if enabled { showOriginal = false }
            }
            Picker("Crop", selection: $edits.crop) {
                ForEach(PhotoEdits.Crop.allCases) { crop in Text(crop.rawValue).tag(crop) }
            }.pickerStyle(.segmented)
            adjustment("Zoom", $edits.zoom, in: 1...3)
            if edits.crop != .original || edits.zoom > 1 {
                adjustment("Crop horizontal position", $edits.x, in: -1...1)
                adjustment("Crop vertical position", $edits.y, in: -1...1)
            }
            TextField("Text overlay", text: $edits.text)
                .textFieldStyle(.roundedBorder)
            if !edits.text.isEmpty {
                adjustment("Text vertical position", $edits.textPosition, in: 0...1)
                adjustment("Text size", $edits.textScale, in: 0.6...1.5)
            }
            Picker("Look", selection: $edits.look) {
                ForEach(PhotoEdits.Look.allCases) { look in Text(look.rawValue).tag(look) }
            }.pickerStyle(.segmented)
            adjustment("Exposure", $edits.exposure, in: -1...1)
            adjustment("Contrast", $edits.contrast, in: 0.5...1.5)
            adjustment("Saturation", $edits.saturation, in: 0...2)
            adjustment("Warmth", $edits.warmth, in: -1...1)
        }
    }

    private func photoCanvas(_ preview: UIImage) -> some View {
        let aspect = preview.size.width / preview.size.height
        return GeometryReader { geometry in
            let width = min(geometry.size.width, geometry.size.height * aspect)
            let size = CGSize(width: width, height: width / aspect)
            ZStack {
                Image(uiImage: preview).resizable()
                if drawing && !showOriginal {
                    Canvas { context, size in
                        let active = PhotoEdits.Stroke(ink: ink, points: stroke)
                        context.fill(active.path(in: size).strokedPath(PhotoEdits.Stroke.style(in: size)),
                                     with: .color(Color(uiColor: ink.color)))
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard size.width > 0, size.height > 0 else { return }
                            stroke.append(CGPoint(
                                x: min(1, max(0, value.location.x / size.width)),
                                y: min(1, max(0, value.location.y / size.height))
                            ))
                        }
                        .onEnded { _ in
                            if !stroke.isEmpty { edits.strokes.append(.init(ink: ink, points: stroke)) }
                            stroke = []
                        })
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .aspectRatio(max(aspect, 0.85), contentMode: .fit)
        .frame(maxHeight: 380)
        .background(.black, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityLabel(showOriginal ? "Original photo" : "Edited photo")
        .gesture(MagnifyGesture()
            .updating($magnification) { value, state, _ in
                if !drawing { state = value.magnification }
            }
            .onEnded { value in
                if !drawing { edits.zoom = min(3, max(1, edits.zoom * value.magnification)) }
            })
    }

    private func videoTools(_ video: DraftVideo) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VideoPlayer(player: video.player).frame(height: 300).accessibilityLabel("Video preview")
            Picker("Video framing", selection: $videoCrop) {
                ForEach(PhotoEdits.Crop.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            adjustment("Trim start", $trimStart, in: 0...1)
            adjustment("Trim end", $trimEnd, in: 0...1)
            Text("\(trimStart * video.duration, format: .number.precision(.fractionLength(1)))–\(trimEnd * video.duration, format: .number.precision(.fractionLength(1))) seconds")
                .font(.caption.monospacedDigit())
            adjustment("Original sound", $originalVolume, in: 0...1)
            Button(audio == nil ? "Add audio from Files" : "Replace audio", systemImage: "music.note") {
                choosingAudio = true
            }
            if audio != nil {
                adjustment("Music volume", $musicVolume, in: 0...1)
                adjustment("Skip into music (seconds)", $musicStart, in: 0...60)
                Button("Remove audio", systemImage: "xmark.circle") {
                    Self.remove(audio)
                    audio = nil
                    clearOutput()
                }
            }
            if let output {
                Button("Preview exported video", systemImage: "play.circle") {
                    video.player.replaceCurrentItem(with: AVPlayerItem(url: output))
                    video.player.play()
                }
            }
        }
    }

    private func adjustment(_ title: String, _ value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline)
            Slider(value: value, in: range).accessibilityLabel(title)
        }
    }

    private func loadSelection() async {
        guard let selection else { return }
        loading = true
        defer { if !Task.isCancelled { loading = false } }
        do {
            let loadedImage: UIImage?
            let loadedVideo: DraftVideo?
            if selection.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                guard let imported = try await selection.loadTransferable(type: ImportedMovie.self) else { throw DraftError.invalidMedia }
                do { loadedVideo = try await DraftVideo(url: imported.url) }
                catch { Self.remove(imported.url); throw error }
                loadedImage = nil
            } else {
                guard let data = try await selection.loadTransferable(type: Data.self),
                      let photo = UIImage(data: data) else { throw DraftError.invalidMedia }
                loadedImage = photo
                loadedVideo = nil
            }
            guard !Task.isCancelled else { Self.remove(loadedVideo?.url); return }
            clearOutput()
            video?.player.pause()
            Self.remove(video?.url)
            Self.remove(audio)
            audio = nil
            image = loadedImage
            video = loadedVideo
            edits = PhotoEdits(crop: destination == .story ? .story : .original)
            showOriginal = false
            drawing = false
            stroke = []
            videoCrop = destination == .story ? .story : .original
            trimStart = 0
            trimEnd = 1
            musicStart = 0
            originalVolume = 1
            musicVolume = 0.7
        } catch {
            if !Task.isCancelled { self.error = "This photo or video couldn’t be opened." }
        }
    }

    private func prepare() async {
        guard !exporting else { return }
        exporting = true
        defer { exporting = false }
        do {
            if let video {
                output = try await video.export(start: trimStart, end: trimEnd, music: audio,
                                                musicStart: musicStart, originalVolume: originalVolume, musicVolume: musicVolume,
                                                crop: videoCrop)
            } else if let image, let data = edits.render(image, maxSide: 2160)?.jpegData(compressionQuality: 0.93) {
                let url = Self.temporaryURL(extension: "jpg")
                try data.write(to: url, options: .atomic)
                output = url
            } else { throw DraftError.invalidMedia }
        } catch { self.error = error.localizedDescription }
    }

    private func clearOutput() {
        storyPublished = false
        storyOperation = UUID()
        if let video, output != nil {
            video.player.replaceCurrentItem(with: AVPlayerItem(url: video.url))
        }
        Self.remove(output)
        output = nil
    }

    nonisolated static func temporaryURL(extension ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
    }

    nonisolated static func remove(_ url: URL?) {
        if let url { try? FileManager.default.removeItem(at: url) }
    }
}

private struct ImportedMovie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { file in
            let url = MediaDraftEditor.temporaryURL(extension: file.file.pathExtension)
            try FileManager.default.copyItem(at: file.file, to: url)
            return Self(url: url)
        }
    }
}

private enum DraftError: LocalizedError {
    case invalidMedia, invalidTrim, invalidAudio
    var errorDescription: String? {
        switch self {
        case .invalidMedia: "This media couldn’t be prepared."
        case .invalidTrim: "Set the end of the clip after the start."
        case .invalidAudio: "Choose a supported audio file and a start point within the track."
        }
    }
}

struct PhotoEdits: Equatable {
    enum Crop: String, CaseIterable, Identifiable {
        case original = "Original", square = "1:1", portrait = "4:5", story = "9:16"
        var id: Self { self }
        var ratio: CGFloat? {
            switch self {
            case .original: nil
            case .square: 1
            case .portrait: 4.0 / 5
            case .story: 9.0 / 16
            }
        }
    }

    enum Look: String, CaseIterable, Identifiable {
        case natural = "Natural", mono = "Mono", vivid = "Vivid", soft = "Soft"
        var id: Self { self }
    }

    enum Ink: String, CaseIterable, Identifiable {
        case white = "White", black = "Black", blue = "Blue", pink = "Pink"
        var id: Self { self }
        var color: UIColor {
            switch self {
            case .white: .white
            case .black: .black
            case .blue: .systemBlue
            case .pink: .systemPink
            }
        }
    }

    struct Stroke: Equatable {
        let ink: Ink
        let points: [CGPoint]

        static func style(in size: CGSize) -> StrokeStyle {
            StrokeStyle(lineWidth: max(1, min(size.width, size.height) * 0.018), lineCap: .round, lineJoin: .round)
        }

        func path(in size: CGSize) -> Path {
            let scaled = points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
            var path = Path()
            if let first = scaled.first {
                path.move(to: first)
                if scaled.count == 1 {
                    path.addLine(to: CGPoint(x: first.x + 0.01, y: first.y))
                } else {
                    path.addLines(scaled)
                }
            }
            return path
        }
    }

    var crop: Crop = .original
    var look: Look = .natural
    var zoom = 1.0
    var x = 0.0
    var y = 0.0
    var turns = 0
    var text = ""
    var textPosition = 0.9
    var textScale = 1.0
    var strokes = [Stroke]()
    var exposure = 0.0
    var contrast = 1.0
    var saturation = 1.0
    var warmth = 0.0
    private static let context = CIContext()

    func render(_ image: UIImage, maxSide: CGFloat) -> UIImage? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let rotated = turns % 2 != 0
        let width = rotated ? image.size.height : image.size.width
        let height = rotated ? image.size.width : image.size.height
        let aspect = crop.ratio ?? width / height
        let cropWidth = min(width, height * aspect) / zoom
        let cropHeight = cropWidth / aspect
        let scale = min(1, maxSide / max(cropWidth, cropHeight))
        let size = CGSize(width: max(1, (cropWidth * scale).rounded()), height: max(1, (cropHeight * scale).rounded()))
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { graphics in
            let context = graphics.cgContext
            context.translateBy(x: size.width / 2 - x * (width - cropWidth) * scale / 2,
                                y: size.height / 2 - y * (height - cropHeight) * scale / 2)
            context.rotate(by: CGFloat(turns) * .pi / 2)
            let drawnWidth = image.size.width * scale
            let drawnHeight = image.size.height * scale
            image.draw(in: CGRect(x: -drawnWidth / 2, y: -drawnHeight / 2, width: drawnWidth, height: drawnHeight))
        }
        guard let base = CIImage(image: rendered) else { return nil }
        let colors = CIFilter.colorControls()
        colors.inputImage = base
        colors.contrast = Float(contrast * (look == .vivid ? 1.1 : look == .soft ? 0.9 : 1))
        colors.saturation = Float(saturation * (look == .mono ? 0 : look == .vivid ? 1.35 : 1))
        let lighting = CIFilter.exposureAdjust()
        lighting.inputImage = colors.outputImage
        lighting.ev = Float(exposure)
        let temperature = CIFilter.temperatureAndTint()
        temperature.inputImage = lighting.outputImage
        temperature.neutral = CIVector(x: 6500, y: 0)
        temperature.targetNeutral = CIVector(x: 6500 - warmth * 2300, y: 0)
        guard let result = temperature.outputImage,
              let pixels = Self.context.createCGImage(result, from: base.extent) else { return nil }
        let photo = UIImage(cgImage: pixels)
        let overlay = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        guard !overlay.isEmpty || !strokes.isEmpty else { return photo }
        return UIGraphicsImageRenderer(size: size, format: format).image { graphics in
            photo.draw(in: CGRect(origin: .zero, size: size))
            for stroke in strokes {
                let outline = stroke.path(in: size).strokedPath(Stroke.style(in: size))
                graphics.cgContext.setFillColor(stroke.ink.color.cgColor)
                graphics.cgContext.addPath(outline.cgPath)
                graphics.cgContext.fillPath()
            }
            guard !overlay.isEmpty else { return }
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byTruncatingTail
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: max(8, min(size.width, size.height) * 0.06 * textScale)),
                .foregroundColor: UIColor.white,
                .strokeColor: UIColor.black,
                .strokeWidth: -4,
                .paragraphStyle: paragraph
            ]
            let region = CGRect(x: size.width * 0.08, y: size.height * 0.76 * textPosition, width: size.width * 0.84, height: size.height * 0.24)
            (overlay as NSString).draw(with: region, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs, context: nil)
        }
    }
}

@MainActor
struct DraftVideo {
    let url: URL
    let duration: Double
    let player: AVPlayer

    init(url: URL) async throws {
        self.url = url
        let asset = AVURLAsset(url: url)
        let length = try await asset.load(.duration).seconds
        guard length.isFinite, length > 0, !(try await asset.loadTracks(withMediaType: .video)).isEmpty else {
            throw DraftError.invalidMedia
        }
        duration = length
        player = AVPlayer(url: url)
    }

    func export(start: Double, end: Double, music: URL?, musicStart: Double,
                originalVolume: Double, musicVolume: Double, crop: PhotoEdits.Crop = .original) async throws -> URL {
        guard end - start >= min(0.1 / duration, 1) else { throw DraftError.invalidTrim }
        let asset = AVURLAsset(url: url)
        let composition = AVMutableComposition()
        guard let source = try await asset.loadTracks(withMediaType: .video).first,
              let picture = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw DraftError.invalidMedia
        }
        let requested = CMTimeRange(start: CMTime(seconds: start * duration, preferredTimescale: 600),
                                    end: CMTime(seconds: end * duration, preferredTimescale: 600))
        let timeRange = requested.intersection(try await source.load(.timeRange))
        guard timeRange.duration.seconds > 0 else { throw DraftError.invalidTrim }
        try picture.insertTimeRange(timeRange, of: source, at: .zero)
        let orientation = try await source.load(.preferredTransform)
        if crop == .original { picture.preferredTransform = orientation }
        var mixParameters = [AVAudioMixInputParameters]()
        if let sourceSound = try await asset.loadTracks(withMediaType: .audio).first {
            let overlap = timeRange.intersection(try await sourceSound.load(.timeRange))
            if overlap.duration.seconds > 0, let sound = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                try sound.insertTimeRange(overlap, of: sourceSound, at: overlap.start - timeRange.start)
                let level = AVMutableAudioMixInputParameters(track: sound)
                level.setVolume(Float(originalVolume), at: .zero)
                mixParameters.append(level)
            }
        }
        if let music {
            let musicAsset = AVURLAsset(url: music)
            guard let sourceMusic = try await musicAsset.loadTracks(withMediaType: .audio).first,
                  let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw DraftError.invalidAudio
            }
            let available = try await sourceMusic.load(.timeRange)
            let inPoint = available.start + CMTime(seconds: musicStart, preferredTimescale: 600)
            let length = CMTimeMinimum(available.end - inPoint, timeRange.duration)
            guard length.seconds > 0 else { throw DraftError.invalidAudio }
            try track.insertTimeRange(CMTimeRange(start: inPoint, duration: length), of: sourceMusic, at: .zero)
            let level = AVMutableAudioMixInputParameters(track: track)
            level.setVolume(Float(musicVolume), at: .zero)
            mixParameters.append(level)
        }
        let mix = AVMutableAudioMix()
        mix.inputParameters = mixParameters
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw DraftError.invalidMedia
        }
        session.audioMix = mix
        if let ratio = crop.ratio {
            let size = try await source.load(.naturalSize)
            let oriented = CGRect(origin: .zero, size: size).applying(orientation)
            guard oriented.width >= 2, oriented.height >= 2 else { throw DraftError.invalidMedia }
            let cropHeight = min(oriented.height, oriented.width / ratio)
            let renderSize = CGSize(width: max(2, floor(cropHeight * ratio / 2) * 2),
                                    height: max(2, floor(cropHeight / 2) * 2))
            let centered = orientation.concatenating(CGAffineTransform(
                translationX: -oriented.minX - (oriented.width - renderSize.width) / 2,
                y: -oriented.minY - (oriented.height - renderSize.height) / 2
            ))
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: picture)
            layer.setTransform(centered, at: .zero)
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: .zero, duration: timeRange.duration)
            instruction.layerInstructions = [layer]
            let framing = AVMutableVideoComposition()
            framing.renderSize = renderSize
            let sourceFrameRate = try await source.load(.nominalFrameRate)
            let frameRate = sourceFrameRate.isFinite && sourceFrameRate >= 1 ? min(sourceFrameRate, 120) : 30
            framing.frameDuration = CMTime(seconds: 1 / Double(frameRate), preferredTimescale: 60000)
            framing.instructions = [instruction]
            session.videoComposition = framing
        }
        let file = MediaDraftEditor.temporaryURL(extension: "mp4")
        do {
            if #available(iOS 18, *) {
                try await session.export(to: file, as: .mp4)
            } else {
                session.outputURL = file
                session.outputFileType = .mp4
                await session.export()
                guard session.status == .completed else { throw session.error ?? DraftError.invalidMedia }
            }
            return file
        } catch {
            MediaDraftEditor.remove(file)
            throw error
        }
    }
}
