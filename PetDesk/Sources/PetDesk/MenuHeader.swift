import AppKit
import SwiftUI

/// What the card at the top of the menu shows about the current pet.
struct MenuHeaderInfo {
    struct Growth {
        let stage: String
        let progress: Double
        let caption: String
    }
    let name: String
    let thumbnail: NSImage
    let subtitle: String
    let growth: Growth?
    let mood: Double?
    let energy: Double?
    let warning: String?
    let flow: String?
}

/// The card at the top of the menu: the pet, how it is growing, its mood and energy.
struct MenuHeaderView: View {
    let info: MenuHeaderInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(nsImage: info.thumbnail)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 44, height: 44)
                    .padding(4)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(info.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            if info.growth != nil || info.mood != nil || info.energy != nil {
                VStack(alignment: .leading, spacing: 7) {
                    if let growth = info.growth {
                        StatMeter(symbol: "leaf.fill", label: "Рост", value: growth.progress, color: .green,
                              text: (Double(Int((growth.progress * 100).rounded(.down))) / 100).formatted(.percent))
                    }
                    if let mood = info.mood {
                        StatMeter(symbol: "heart.fill", label: "Настроение", value: mood, color: .pink,
                              text: (Double(Int((mood * 100).rounded())) / 100).formatted(.percent))
                    }
                    if let energy = info.energy {
                        StatMeter(symbol: "bolt.fill", label: "Бодрость", value: energy, color: .orange,
                              text: (Double(Int((energy * 100).rounded())) / 100).formatted(.percent))
                    }
                    if let growth = info.growth {
                        Text(growth.caption)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let flow = info.flow {
                Label(flow, systemImage: "wind")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            if let warning = info.warning {
                Label(warning, systemImage: "cup.and.saucer.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .frame(width: 280, alignment: .leading)
    }

    /// A menu item that shows the card; it is not selectable.
    static func menuItem(_ info: MenuHeaderInfo) -> NSMenuItem {
        let hosting = NSHostingView(rootView: MenuHeaderView(info: info))
        hosting.frame.size = hosting.fittingSize
        let item = NSMenuItem()
        item.view = hosting
        item.isEnabled = false
        return item
    }
}

/// One line: icon, name, a slim bar, the value.
struct StatMeter: View {
    let symbol: String
    let label: LocalizedStringKey
    let value: Double
    let color: SwiftUI.Color
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 14)
            Text(label)
                .font(.system(size: 11))
                .frame(width: 74, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(color.gradient)
                        .frame(width: max(5, geo.size.width * min(max(value, 0), 1)))
                }
            }
            .frame(height: 5)
            Text(text)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 34, alignment: .trailing)
        }
    }
}

/// Small still pictures of pets for the menu.
enum PetThumbnail {
    private static var cache: [String: NSImage] = [:]

    static func image(_ pet: Pet, stage: PetLife.Stage = .adult, size: CGFloat) -> NSImage {
        let key = "\(pet.id)|\(stage.key)|\(size)"
        if let cached = cache[key] { return cached }
        // The art sits in the lower part of the canvas; most of the headroom above it is left out.
        let canvas = PetRenderer.canvas
        let source = CGRect(x: 0, y: PetRenderer.headroom * 0.75, width: canvas.width, height: canvas.height - PetRenderer.headroom * 0.75)
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            let scale = min(rect.width / source.width, rect.height / source.height)
            cg.translateBy(x: (rect.width - source.width * scale) / 2, y: (rect.height - source.height * scale) / 2)
            cg.scaleBy(x: scale, y: scale)
            cg.translateBy(x: -source.minX, y: -source.minY)
            var pose = Pose()
            pose.stage = stage
            pose.youth = stage.youth
            PetRenderer.draw(pet, pose: pose)
            return true
        }
        cache[key] = image
        return image
    }
}

extension MenuHeaderView {
    /// `PetDesk --preview-menu out.png` — the menu card for a sample pet, in light and dark.
    @MainActor static func renderPreview(to path: String) {
        let pets = PetLibrary.loadAll()
        let info = MenuHeaderInfo(name: pets[0].name, thumbnail: PetThumbnail.image(pets[0], stage: .teen, size: 88),
                                  subtitle: String(localized: "Подросток"), growth: .init(stage: String(localized: "Подросток"), progress: 0.42,
                                                                       caption: String(localized: "71 300 из 150 000 очков роста до «Взрослый»")),
                                  mood: 0.82, energy: 0.35, warning: String(localized: "Без перерыва 64 мин — пора отдохнуть"),
                                  flow: String(localized: "В потоке сегодня 1 ч 12 мин"))
        let card = HStack(spacing: 0) {
            ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
                VStack(alignment: .leading, spacing: 6) {
                    MenuHeaderView(info: info)
                    HStack(spacing: 6) {
                        ForEach(pets.indices, id: \.self) { i in
                            Image(nsImage: PetThumbnail.image(pets[i], size: 22))
                        }
                    }
                    .padding(.horizontal, 14).padding(.bottom, 10)
                }
                .background(scheme == .dark ? SwiftUI.Color(white: 0.17) : SwiftUI.Color(white: 0.95))
                .environment(\.colorScheme, scheme)
            }
        }
        let renderer = ImageRenderer(content: card)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
