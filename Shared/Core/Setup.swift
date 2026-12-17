import Foundation

/// One saved widget setup, e.g. "Goa trip countdown".
/// `payload` holds the plugin's own config as JSON, so new widget types never change this shape.
struct Setup: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var kind: String
    var name: String
    var style: SetupStyle
    var payload: Data
    var createdAt: Date
    var updatedAt: Date

    init(kind: String, name: String, style: SetupStyle = .init(), payload: Data = Data()) {
        id = UUID()
        self.kind = kind
        self.name = name
        self.style = style
        self.payload = payload
        createdAt = .now
        updatedAt = .now
    }

    // Lenient decoding: new fields must be optional so older files keep loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(String.self, forKey: .kind)
        name = try c.decode(String.self, forKey: .name)
        style = (try? c.decodeIfPresent(SetupStyle.self, forKey: .style)) ?? .init()
        payload = (try? c.decodeIfPresent(Data.self, forKey: .payload)) ?? Data()
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? .now
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? .now
    }

    func config<C: Decodable>(_ type: C.Type) -> C? {
        try? JSONDecoder().decode(type, from: payload)
    }

    mutating func setConfig<C: Encodable>(_ config: C) {
        if let data = try? JSONEncoder().encode(config) { payload = data }
    }
}

struct SetupStyle: Codable, Hashable, Sendable {
    enum Theme: String, Codable, CaseIterable, Identifiable, Sendable {
        // Raw values are stored: never rename. Paper = "Light", Ink = "Dark" in the UI.
        case auto, paper, ink, honey, sage, mist
        case peach, lilac, sky, mint, bubblegum, cherry, navy, cocoa
        var id: String { rawValue }
        var label: String {
            switch self {
            case .auto: "Auto"
            case .paper: "Light"
            case .ink: "Dark"
            case .navy: "Night"
            case .bubblegum: "Candy"
            default: rawValue.capitalized
            }
        }

        /// Older builds stored light/dark/accent.
        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            switch raw {
            case "accent": self = .honey
            case "dark": self = .ink
            case "light": self = .paper
            default: self = Theme(rawValue: raw) ?? .auto
            }
        }
    }

    enum Background: String, Codable, CaseIterable, Identifiable, Sendable {
        case solid, gradient, photo
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
    }

    enum Typeface: String, Codable, CaseIterable, Identifiable, Sendable {
        // Hand-drawn faces first, then clean ones.
        case hand, pencil, scribble, print
        case system, rounded, serif, mono
        var id: String { rawValue }
        var label: String {
            switch self {
            case .system: "SF Pro"
            case .hand: "Marker"
            default: rawValue.capitalized
            }
        }

        /// Hand-lettered faces belong to the Hand-drawn look; the rest to Clean.
        var isPlayful: Bool { [.hand, .pencil, .scribble, .print].contains(self) }

        static func options(for finish: Finish) -> [Typeface] {
            allCases.filter { $0.isPlayful == (finish == .sketch) }
        }
    }

    /// Hand-drawn like the app, or plain.
    enum Finish: String, Codable, CaseIterable, Identifiable, Sendable {
        case sketch, clean
        var id: String { rawValue }
        var label: String { self == .sketch ? "Hand-drawn" : "Clean" }
    }

    static let defaultAccent = "#F5B700"
    static let paddingRange: ClosedRange<Double> = 10...24

    var theme: Theme = .paper
    var finish: Finish = .sketch
    var accentHex: String = SetupStyle.defaultAccent
    var background: Background = .solid
    /// PhotoStore file used when `background == .photo`.
    var photo: String?
    var typeface: Typeface = .hand
    /// Inner padding in points.
    var padding: Double = 16

    init(theme: Theme = .paper, accentHex: String = SetupStyle.defaultAccent, typeface: Typeface = .hand) {
        self.theme = theme
        self.accentHex = accentHex
        self.typeface = typeface
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SetupStyle()
        theme = (try? c.decode(Theme.self, forKey: .theme)) ?? d.theme
        // Setups saved before finishes existed keep their plain look.
        finish = (try? c.decode(Finish.self, forKey: .finish)) ?? .clean
        accentHex = (try? c.decode(String.self, forKey: .accentHex)) ?? d.accentHex
        background = (try? c.decode(Background.self, forKey: .background)) ?? d.background
        photo = try? c.decodeIfPresent(String.self, forKey: .photo)
        typeface = (try? c.decode(Typeface.self, forKey: .typeface)) ?? .system
        padding = min(max((try? c.decode(Double.self, forKey: .padding)) ?? d.padding, Self.paddingRange.lowerBound), Self.paddingRange.upperBound)
    }

    /// Photo file to draw behind the widget, if any.
    var backgroundPhoto: String? { background == .photo ? photo : nil }
}
