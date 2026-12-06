import AppKit
import CoreTransferable
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// A rendered PNG that can be dragged, shared or saved.
struct AvatarFile: Transferable, Sendable {
    let data: Data
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.data }
            .suggestedFileName { $0.name }
    }
}

/// The app's state: the current choices, the rendered preview and the sidebar thumbnails.
@MainActor
@Observable
final class Studio {
    var seed: String { didSet { changed(previewDelay: .milliseconds(150), thumbsDelay: .milliseconds(250)) } }
    var style: Style { didSet { changed(previewDelay: .zero, thumbsDelay: nil) } }
    var palette: PaletteID { didSet { changed(previewDelay: .zero, thumbsDelay: .zero) } }
    var complexity: Double { didSet { changed(previewDelay: .milliseconds(40), thumbsDelay: .milliseconds(400)) } }
    var circleCrop: Bool { didSet { save() } }
    var fitCircle: Bool { didSet { changed(previewDelay: .zero, thumbsDelay: .zero) } }
    /// Percent, 40…150.
    var scale: Double { didSet { changed(previewDelay: .milliseconds(40), thumbsDelay: .milliseconds(400)) } }
    var exportSize: Int { didSet { save() } }

    private(set) var preview: RenderOutput?
    private(set) var thumbnails: [Style: CGImage] = [:]
    private(set) var isRendering = false
    private(set) var status = ""

    var exportFile: AvatarFile?
    var isExporting = false

    static let previewSize = 1024
    static let exportSizes = [512, 1024, 2048]

    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var thumbsTask: Task<Void, Never>?
    @ObservationIgnored private var statusTask: Task<Void, Never>?
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        let d = UserDefaults.standard
        seed = d.string(forKey: "seed") ?? "hello"
        style = Style(rawValue: d.string(forKey: "style") ?? "") ?? .phyllotaxis
        palette = PaletteID(rawValue: d.string(forKey: "palette") ?? "") ?? .auto
        complexity = d.object(forKey: "complexity") as? Double ?? 55
        circleCrop = d.object(forKey: "circleCrop") as? Bool ?? true
        fitCircle = d.object(forKey: "fitCircle") as? Bool ?? true
        scale = d.object(forKey: "scale") as? Double ?? 100
        let size = d.integer(forKey: "exportSize")
        exportSize = Self.exportSizes.contains(size) ? size : 1024
        renderPreview(after: .zero)
        renderThumbnails(after: .zero)
    }

    var fileName: String {
        let safe = seed.replacingOccurrences(of: "[^A-Za-z0-9_-]+", with: "_", options: .regularExpression).prefix(40)
        return "avatar-\(safe.isEmpty ? "seed" : String(safe))-\(style.id).png"
    }

    func currentPalette(_ id: PaletteID) -> Palette { id.palette(seed: seed.isEmpty ? " " : seed) }

    func shuffle() {
        let words = ["orbit", "quill", "fern", "delta", "pixel", "comet", "moss", "prism", "echo", "nova", "lumen", "tidal"]
        let tail = String((0..<4).map { _ in "abcdefghijklmnopqrstuvwxyz0123456789".randomElement()! })
        seed = "\(words.randomElement()!)-\(tail)"
    }

    func export() {
        let job = job(size: exportSize)
        let name = fileName
        flash("Rendering…", persist: true)
        Task {
            let out = await Task.detached(priority: .userInitiated) { Renderer.render(job) }.value
            guard let png = out.png else { self.flash("Export failed"); return }
            self.exportFile = AvatarFile(data: png, name: name)
            self.isExporting = true
            self.status = ""
        }
    }

    func exportFinished(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url): flash("Saved \(url.lastPathComponent)")
        case .failure(let error): flash(error.localizedDescription)
        }
    }

    func copyImage() {
        let job = job(size: exportSize)
        Task {
            let out = await Task.detached(priority: .userInitiated) { Renderer.render(job, encodePNG: false) }.value
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.writeObjects([NSImage(cgImage: out.image, size: NSSize(width: job.size, height: job.size))])
            self.flash("Copied")
        }
    }

    // MARK: - Rendering

    private func job(size: Int, style: Style? = nil) -> RenderJob {
        RenderJob(style: style ?? self.style, seed: seed, palette: palette, complexity: complexity, size: size, fitCircle: fitCircle, scale: scale / 100)
    }

    private func changed(previewDelay: Duration, thumbsDelay: Duration?) {
        save()
        renderPreview(after: previewDelay)
        if let thumbsDelay { renderThumbnails(after: thumbsDelay) }
    }

    private func renderPreview(after delay: Duration) {
        previewTask?.cancel()
        let job = job(size: Self.previewSize)
        isRendering = true
        previewTask = Task {
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            let out = await Task.detached(priority: .userInitiated) { Renderer.render(job) }.value
            guard !Task.isCancelled else { return }
            self.preview = out
            self.isRendering = false
        }
    }

    private func renderThumbnails(after delay: Duration) {
        thumbsTask?.cancel()
        let jobs = Style.allCases.map { job(size: 160, style: $0) }
        thumbsTask = Task {
            if delay > .zero { try? await Task.sleep(for: delay) }
            for job in jobs {
                guard !Task.isCancelled else { return }
                let out = await Task.detached(priority: .utility) { Renderer.render(job, encodePNG: false) }.value
                guard !Task.isCancelled else { return }
                self.thumbnails[job.style] = out.image
            }
        }
    }

    private func flash(_ message: String, persist: Bool = false) {
        statusTask?.cancel()
        status = message
        guard !persist else { return }
        statusTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self.status = ""
        }
    }

    private func save() {
        defaults.set(seed, forKey: "seed")
        defaults.set(style.rawValue, forKey: "style")
        defaults.set(palette.rawValue, forKey: "palette")
        defaults.set(complexity, forKey: "complexity")
        defaults.set(circleCrop, forKey: "circleCrop")
        defaults.set(fitCircle, forKey: "fitCircle")
        defaults.set(scale, forKey: "scale")
        defaults.set(exportSize, forKey: "exportSize")
    }
}
