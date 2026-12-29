import Foundation

/// Acceso al almacén compartido con la extensión de widget (App Group).
/// Solo se guarda un resumen agregado; nunca credenciales ni tokens.
enum SharedWidgetStore {
    static let appGroupID = "group.group.es.everfolkstudio.libretadigital"
    static let summaryKey = "libretadigital.widget.summary"
    static let widgetKind = "HuchaWidget"

    private static func defaults() -> UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func save(_ summary: SharedWidgetSummary) {
        guard let data = try? encoder.encode(summary) else { return }
        defaults().set(data, forKey: summaryKey)
    }

    static func load() -> SharedWidgetSummary? {
        guard let data = defaults().data(forKey: summaryKey) else { return nil }
        return try? decoder.decode(SharedWidgetSummary.self, from: data)
    }

    static func clear() {
        defaults().removeObject(forKey: summaryKey)
    }

    /// Alterna el modo discreto del widget y devuelve el nuevo estado.
    @discardableResult
    static func toggleDiscreet() -> Bool {
        var summary = load() ?? .empty
        summary.isDiscreet.toggle()
        save(summary)
        return summary.isDiscreet
    }
}
