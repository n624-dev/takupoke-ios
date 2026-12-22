import Foundation
#if canImport(SwiftUI)
import SwiftUI
import Combine
#endif

enum MainColor: String, CaseIterable, Identifiable {
    case systemDefault = "default"
    case blue, green, yellow, orange, red, pink, purple

    static let storageKey = "mainColor"

    func save(in defaults: UserDefaults = .standard) {
        if self == .systemDefault {
            defaults.removeObject(forKey: Self.storageKey)
        } else {
            defaults.set(rawValue, forKey: Self.storageKey)
        }
    }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .systemDefault: return NSLocalizedString("デフォルト", comment: "Main Color picker option.")
        case .blue: return NSLocalizedString("青", comment: "Main Color picker option.")
        case .yellow: return NSLocalizedString("黄色", comment: "Main Color picker option.")
        case .green: return NSLocalizedString("緑", comment: "Main Color picker option.")
        case .orange: return NSLocalizedString("オレンジ", comment: "Main Color picker option.")
        case .red: return NSLocalizedString("赤", comment: "Main Color picker option.")
        case .pink: return NSLocalizedString("ピンク", comment: "Main Color picker option.")
        case .purple: return NSLocalizedString("紫", comment: "Main Color picker option.")
        }
    }
    #if canImport(SwiftUI)
    static let lightYellow = Color(.sRGB, red: 1, green: 0.8, blue: 0)

    func color(for scheme: ColorScheme, contrast: ColorSchemeContrast) -> Color? {
        switch self {
        case .systemDefault: return nil
        case .blue: return .blue
        case .yellow:
            return scheme == .light ? Self.lightYellow : .yellow
        case .green: return .green
        case .orange: return .orange
        case .red: return .red
        case .pink: return .pink
        case .purple: return .purple
        }
    }

    func usesLightYellow(in scheme: ColorScheme) -> Bool {
        self == .yellow && scheme == .light
    }

    /// Text on a shape filled with the color: white is unreadable on the bright ones.
    var filledLabelColor: Color {
        switch self {
        case .yellow, .green, .orange: return .black
        case .systemDefault, .blue, .red, .pink, .purple: return .white
        }
    }

    // Custom text and shapes need a concrete color; use the inherited accent
    // when the user has not selected an override.
    func displayColor(for scheme: ColorScheme, contrast: ColorSchemeContrast) -> Color {
        color(for: scheme, contrast: contrast) ?? .accentColor
    }
    #endif
}

#if canImport(SwiftUI)
@MainActor
final class MainColorModel: ObservableObject {
    @Published private(set) var selection: MainColor
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selection = defaults.string(forKey: MainColor.storageKey)
            .flatMap(MainColor.init(rawValue:)) ?? .systemDefault
    }

    func select(_ color: MainColor) {
        color.save(in: defaults)
        selection = color
    }
}

@MainActor
struct MainColorScope: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @StateObject private var model = MainColorModel()

    func body(content: Content) -> some View {
        content.environmentObject(model).tint(model.selection.color(for: scheme, contrast: contrast))
    }
}

@available(macOS 14.0, *)
struct WeekControlAccent: ShapeStyle {
    let theme: MainColor

    func resolve(in environment: EnvironmentValues) -> Color {
        theme.displayColor(for: environment.colorScheme, contrast: environment.colorSchemeContrast)
    }
}
#endif
