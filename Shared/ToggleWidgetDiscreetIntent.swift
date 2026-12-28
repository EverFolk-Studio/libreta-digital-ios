import AppIntents
import WidgetKit

/// Botón interactivo del widget: alterna el modo discreto sin abrir la app.
struct ToggleWidgetDiscreetIntent: AppIntent {
    static let title: LocalizedStringResource = "Ocultar o mostrar cifras del widget"
    static let description = IntentDescription("Alterna el modo discreto del widget de Tesorería.")
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
        _ = SharedWidgetStore.toggleDiscreet()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
