import SwiftUI

struct ContentView: View {
    @Bindable var studio: Studio
    @State private var showControls = true

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { studio.style }, set: { if let s = $0 { studio.style = s } })) {
                Section("Formulas") {
                    ForEach(Style.allCases) { style in
                        StyleRow(style: style, thumbnail: studio.thumbnails[style])
                            .tag(style)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            PreviewPane(studio: studio)
                .inspector(isPresented: $showControls) {
                    ControlsPanel(studio: studio)
                        .inspectorColumnWidth(min: 290, ideal: 310, max: 400)
                }
                .toolbar {
                    ToolbarItemGroup {
                        Button("Shuffle", systemImage: "dice") { studio.shuffle() }
                            .help("Shuffle (⌘R)")
                        Button("Copy Image", systemImage: "doc.on.doc") { studio.copyImage() }
                            .help("Copy (⇧⌘C)")
                        Button("Export PNG", systemImage: "square.and.arrow.down") { studio.export() }
                            .help("Export PNG (⌘S)")
                        Button("Controls", systemImage: "sidebar.trailing") { showControls.toggle() }
                            .help(showControls ? "Hide controls" : "Show controls")
                    }
                }
        }
        .navigationTitle("Avatar Mint")
        .navigationSubtitle(studio.seed)
        .fileExporter(isPresented: $studio.isExporting, item: studio.exportFile,
                      contentTypes: [.png], defaultFilename: studio.fileName) { result in
            studio.exportFinished(result)
        }
    }
}

private struct StyleRow: View {
    let style: Style
    let thumbnail: CGImage?

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 2).resizable()
                } else {
                    Rectangle().fill(.quaternary)
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(.rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.separator, lineWidth: 0.5))

            VStack(alignment: .leading, spacing: 1) {
                Text(style.name)
                Text(style.tagline).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

private struct PreviewPane: View {
    let studio: Studio

    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { geo in
                let side = max(160, min(geo.size.width, geo.size.height) - 56)
                ZStack {
                    if studio.circleCrop {
                        RoundedRectangle(cornerRadius: 2)
                            .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                            .frame(width: side, height: side)
                            .accessibilityHidden(true)
                    }
                    if let p = studio.preview {
                        avatar(p, side: side)
                    } else {
                        ProgressView("Drawing…")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            VStack(spacing: 4) {
                Text(studio.style.name).font(.title2.weight(.semibold))
                Text(studio.preview?.formula ?? " ")
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .lineLimit(3)
                Text(studio.status.isEmpty ? " " : studio.status)
                    .font(.callout)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
        .background(.background.secondary)
    }

    @ViewBuilder
    private func avatar(_ p: RenderOutput, side: CGFloat) -> some View {
        let shape = studio.circleCrop ? AnyShape(Circle()) : AnyShape(Rectangle())
        let image = Image(decorative: p.image, scale: 1)
            .resizable()
            .interpolation(.high)
            .frame(width: side, height: side)
            .clipShape(shape)
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            .opacity(studio.isRendering ? 0.7 : 1)
            .animation(.easeOut(duration: 0.2), value: studio.circleCrop)
            .accessibilityLabel("\(studio.style.name), \(studio.seed)")
        if let png = p.png {
            image.draggable(AvatarFile(data: png, name: studio.fileName)) {
                Image(decorative: p.image, scale: 1).resizable().frame(width: 128, height: 128).clipShape(shape)
            }
        } else {
            image
        }
    }
}

private struct ControlsPanel: View {
    @Bindable var studio: Studio

    var body: some View {
        Form {
            Section("Text") {
                TextField("Text", text: $studio.seed, prompt: Text("Any text"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                Button("Shuffle", systemImage: "dice") { studio.shuffle() }
            }

            Section("Palette") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
                    ForEach(PaletteID.allCases) { id in
                        PaletteChip(name: id.name, palette: studio.currentPalette(id), selected: id == studio.palette) {
                            studio.palette = id
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Shape") {
                LabeledContent {
                    HStack {
                        Slider(value: $studio.complexity, in: 0...100)
                        Text("\(Int(studio.complexity))").monospacedDigit().frame(width: 28, alignment: .trailing)
                    }
                } label: {
                    Text("Complexity")
                }
                LabeledContent {
                    HStack {
                        Slider(value: $studio.scale, in: 40...150, step: 5)
                        Text("\(Int(studio.scale))%").monospacedDigit().frame(width: 40, alignment: .trailing)
                    }
                } label: {
                    Text("Scale")
                }
                Toggle("Circle preview", isOn: $studio.circleCrop)
                Toggle("Fit to circle", isOn: $studio.fitCircle)
            }

            Section("Export") {
                Picker("Size", selection: $studio.exportSize) {
                    ForEach(Studio.exportSizes, id: \.self) { Text("\($0) × \($0) px").tag($0) }
                }
                HStack {
                    Button("Export PNG…") { studio.export() }
                        .buttonStyle(.borderedProminent)
                    Button("Copy") { studio.copyImage() }
                    Spacer()
                    if let png = studio.preview?.png {
                        ShareLink(item: AvatarFile(data: png, name: studio.fileName),
                                  preview: SharePreview(studio.fileName)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .labelStyle(.iconOnly)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct PaletteChip: View {
    let name: String
    let palette: Palette
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 0) {
                    ForEach(Array(([palette.bg] + palette.cols).enumerated()), id: \.offset) { _, c in
                        Rectangle().fill(Color(cgColor: c.cgColor))
                    }
                }
                .frame(height: 16)
                .clipShape(.rect(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator, lineWidth: 0.5))
                Text(name).font(.caption)
            }
            .padding(6)
            .background(selected ? Color.accentColor.opacity(0.15) : .clear, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
