import SwiftUI
import SwiftData
import Observation

// MARK: - Tamaño de letra

enum AppFontSize: String, CaseIterable, Identifiable {
    case small = "Pequeña"
    case normal = "Normal"
    case large = "Grande"
    case extraLarge = "Extra grande"

    var id: String { rawValue }

    var scale: CGFloat {
        switch self {
        case .small: return 0.85
        case .normal: return 1.0
        case .large: return 1.15
        case .extraLarge: return 1.30
        }
    }

    var dynamicTypeSize: DynamicTypeSize {
        switch self {
        case .small: return .small
        case .normal: return .large
        case .large: return .xxLarge
        case .extraLarge: return .xxxLarge
        }
    }
}

// MARK: - Apariencia

@Observable
@MainActor
final class AppAppearanceSettings {
    var fontSize: AppFontSize {
        didSet {
            UserDefaults.standard.set(fontSize.rawValue, forKey: "watchlist_font_size")
        }
    }

    init() {
        let saved = UserDefaults.standard.string(forKey: "watchlist_font_size")
        fontSize = AppFontSize(rawValue: saved ?? "") ?? .normal
    }
}

// MARK: - Aplicación

@main
@MainActor
struct WatchlistApp: App {
    static let sharedModelContainer: ModelContainer = {
        let schema = Schema([TVSeries.self, Episode.self])
        let persistentConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [persistentConfiguration])
        } catch {
            // Evita cerrar la app si el almacén persistente existente no puede abrirse.
            let fallbackConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: schema, configurations: [fallbackConfiguration])
            } catch {
                fatalError("No se pudo iniciar SwiftData: \(error)")
            }
        }
    }()

    @State private var appearance = AppAppearanceSettings()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(appearance)
                .environment(\.dynamicTypeSize, appearance.fontSize.dynamicTypeSize)
        }
        .modelContainer(Self.sharedModelContainer)
    }
}
