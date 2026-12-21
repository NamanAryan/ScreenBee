import PhotosUI
import SwiftUI
import WidgetKit

struct PhotoConfig: Codable, Hashable, Sendable {
    /// File names in PhotoStore (or `bundle:` samples).
    var photos: [String] = []
    var rotation = Rotation()
    /// Crop to fill the widget, or fit the whole photo.
    var fill = true
    var showName = false

    init(photos: [String] = []) {
        self.photos = photos
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        photos = (try? c.decode([String].self, forKey: .photos)) ?? []
        rotation = (try? c.decode(Rotation.self, forKey: .rotation)) ?? Rotation()
        fill = (try? c.decode(Bool.self, forKey: .fill)) ?? true
        showName = (try? c.decode(Bool.self, forKey: .showName)) ?? false
    }
}

enum PhotoPlugin: WidgetPlugin {
    static let info = PluginInfo(
        kind: "photos",
        title: "Photos",
        blurb: "An album on rotation",
        detail: "Photos you pick, shuffled on a timer.\nKept on this phone only.",
        symbol: "photo.on.rectangle",
        families: [.systemSmall, .systemMedium, .systemLarge],
        fullBleed: true
    )

    static var defaultConfig: PhotoConfig { PhotoConfig() }

    static var sampleSetup: Setup {
        var c = PhotoConfig(photos: [PhotoStore.bundlePrefix + "sample-flower.jpg"])
        c.showName = true
        return setup(name: "In bloom", config: c)
    }

    static func layoutEditor(_ config: Binding<PhotoConfig>) -> PhotoLayoutEditor { PhotoLayoutEditor(config: config) }

    static func summary(_ config: PhotoConfig) -> String? {
        config.photos.count == 1 ? "1 photo" : "\(config.photos.count) photos"
    }

    static func content(_ config: PhotoConfig, ctx: RenderContext) -> PhotoView { PhotoView(config: config, ctx: ctx) }

    static func editor(_ config: Binding<PhotoConfig>) -> PhotoEditor { PhotoEditor(config: config) }

    static func refreshDates(_ config: PhotoConfig, setupID: UUID, now: Date) -> [Date] {
        var dates = Rotator.refreshDates(config.rotation, count: config.photos.count, now: now, setupID: setupID, maxEntries: 10)
        // Redraw without → once the tap-to-show time is over.
        if let hide = ControlsReveal.hideDate(setupID, now: now) { dates.append(hide) }
        return Array(Set(dates)).sorted()
    }

    static func files(_ config: PhotoConfig) -> [String] { config.photos.filter { !PhotoStore.isBundled($0) } }
}

/// Edge-to-edge photo. Tap it to show → for a few seconds.
struct PhotoView: View {
    let config: PhotoConfig
    let ctx: RenderContext

    private var canAdvance: Bool { config.photos.count > 1 && ctx.showsBackground }

    var body: some View {
        ZStack {
            if canAdvance {
                // The whole photo is a button that reveals →.
                Button(intent: RevealControlsIntent(setupID: ctx.setupID)) { photoLayer }
                    .buttonStyle(.plain)
            } else {
                photoLayer
            }
            if canAdvance && ControlsReveal.isVisible(ctx.setupID, at: ctx.now) {
                NextButton(setupID: ctx.setupID, foreground: .white, fill: .black.opacity(0.45), size: 38)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(10)
            }
        }
    }

    private var photoLayer: some View {
        Color.clear
            .overlay { photo }
            .clipped()
            .overlay {
                if config.showName && !config.photos.isEmpty {
                    LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: .black.opacity(0.5), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if config.showName && !config.photos.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "photo").font(.system(size: 11, weight: .semibold))
                        Text(ctx.name)
                            .font(ctx.look.face.isPlayful ? ctx.look.face.words(15, weight: 700) : .system(size: 13, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(ctx.look.sketch ? 20 : 16)
                }
            }
            .contentShape(Rectangle())
    }

    @ViewBuilder private var photo: some View {
        if config.photos.isEmpty {
            ZStack {
                ctx.look.background
                VStack(spacing: 4) {
                    Image(systemName: "photo.badge.plus").font(.system(size: 22))
                    Text("Add photos in ScreenBee").font(.system(size: 11, weight: .medium)).multilineTextAlignment(.center)
                }
                .foregroundStyle(ctx.look.ink2)
                .padding(8)
            }
        } else {
            let name = config.photos[Rotator.index(count: config.photos.count, rotation: config.rotation, setupID: ctx.setupID, now: ctx.now)]
            if let image = PhotoStore.load(name, maxPixel: ctx.family.photoPixels) {
                ZStack {
                    if !config.fill {
                        // Fit: blurred copy behind instead of empty bars.
                        Image(platformImage: image).resizable().scaledToFill().blur(radius: 18).opacity(0.7)
                    }
                    Image(platformImage: image)
                        .resizable()
                        .widgetAccentedRenderingMode(.fullColor)
                        .aspectRatio(contentMode: config.fill ? .fill : .fit)
                }
                .accessibilityLabel("Photo")
            } else {
                ctx.look.background
            }
        }
    }
}

struct PhotoEditor: View {
    @Binding var config: PhotoConfig
    @State private var picked: [PhotosPickerItem] = []
    @State private var importing = 0

    var body: some View {
        let busy = importing > 0
        FormSection("Photos (\(config.photos.count))", footer: "ScreenBee keeps its own small copies on this phone, so the widget still works if you delete the originals.") {
            PhotosPicker(selection: $picked, maxSelectionCount: 50, matching: .images) {
                AddPhotosLabel(busy: busy)
            }
            if !config.photos.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 6)], spacing: 6) {
                    ForEach(config.photos, id: \.self) { name in
                        PhotoThumb(name: name)
                            .overlay(alignment: .topTrailing) {
                                Button {
                                    config.photos.removeAll { $0 == name }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.55))
                                }
                                .buttonStyle(.plain)
                                .padding(3)
                                .accessibilityLabel("Remove photo")
                            }
                    }
                }
                .padding(10)
            }
        }
        .onChange(of: picked) {
            Task { await importPicked() }
        }
        RotationEditor(rotation: $config.rotation, items: "photos")
        Text("On your Home Screen, tap the photo to show →, then tap → for the next one.")
            .appFont(12.5, relativeTo: .caption)
            .foregroundStyle(Palette.ink2)
            .padding(.horizontal, 6)
    }

    private func importPicked() async {
        let items = picked
        guard !items.isEmpty else { return }
        picked = []
        importing += items.count
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let name = await PhotoStore.importImage(data) {
                config.photos.append(name)
            }
            importing -= 1
        }
    }
}

/// Fill/Fit and the name label, in the Layout tab.
struct PhotoLayoutEditor: View {
    @Binding var config: PhotoConfig

    var body: some View {
        FormSection("Photo") {
            FormRow("Fit") {
                Picker("Fit", selection: $config.fill) {
                    Text("Fill").tag(true)
                    Text("Fit").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 140)
            }
            FormToggleRow("Show name on photo", isOn: $config.showName)
        }
    }
}

struct AddPhotosLabel: View {
    let busy: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "photo.badge.plus")
            Text("Add photos")
            Spacer()
            if busy { ProgressView() }
        }
        .appFont(16, .medium)
        .foregroundStyle(Palette.actionText)
        .padding(.horizontal, 14)
        .frame(minHeight: 46)
        .contentShape(Rectangle())
    }
}

struct PhotoThumb: View {
    let name: String
    @State private var image: PlatformImage?

    var body: some View {
        Palette.bed
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image { Image(platformImage: image).resizable().scaledToFill() }
            }
            .clipShape(.rect(cornerRadius: 8, style: .continuous))
            .task { image = PhotoStore.load(name, maxPixel: 200) }
    }
}
