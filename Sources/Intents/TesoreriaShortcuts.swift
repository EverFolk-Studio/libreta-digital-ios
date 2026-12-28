import AppIntents
import Foundation

/// "¿Cuál es mi liquidez en Tesorería?" — lee el resumen agregado del App Group
/// y respeta el modo discreto del widget.
struct GetLiquidityIntent: AppIntent {
    static let title: LocalizedStringResource = "Consultar liquidez en Tesorería"
    static let description = IntentDescription("Consulta tu liquidez total disponible guardada por Tesorería.")
    static var openAppWhenRun: Bool { false }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let summary = SharedWidgetStore.load() else {
            return .result(
                dialog: "Abre Tesorería y sincroniza tus bancos para poder consultar tu liquidez."
            )
        }
        if summary.isDiscreet {
            return .result(
                dialog: "Tus cifras están ocultas en modo discreto. Abre Tesorería o pulsa el ojo del widget para mostrarlas."
            )
        }
        let style = Decimal.FormatStyle.Currency(code: summary.currencyCode, locale: Locale(identifier: "es_ES"))
        let amount = summary.totalLiquidity.formatted(style)
        return .result(dialog: "Tu liquidez total en Tesorería es de \(amount).")
    }
}

/// "Sincroniza mis bancos en Tesorería" — abre la app y deja una marca para sincronizar al activarse.
struct SyncBanksIntent: AppIntent {
    static let title: LocalizedStringResource = "Sincronizar bancos en Tesorería"
    static let description = IntentDescription("Abre Tesorería y sincroniza tus bancos conectados.")
    static var openAppWhenRun: Bool { true }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        UserDefaults.standard.set(true, forKey: AppStorageKeys.pendingSyncFromShortcut)
        return .result(dialog: "Abriendo Tesorería para sincronizar tus bancos.")
    }
}

/// Frases en español para Siri y la app Atajos.
struct TesoreriaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetLiquidityIntent(),
            phrases: [
                "¿Cuál es mi liquidez en \(.applicationName)?",
                "Cuánto dinero tengo en \(.applicationName)",
                "Consulta mi liquidez en \(.applicationName)"
            ],
            shortTitle: "Consultar liquidez",
            systemImageName: "banknote.fill"
        )
        AppShortcut(
            intent: SyncBanksIntent(),
            phrases: [
                "Sincroniza mis bancos en \(.applicationName)",
                "Actualiza mis bancos en \(.applicationName)",
                "Sincronizar \(.applicationName)"
            ],
            shortTitle: "Sincronizar bancos",
            systemImageName: "arrow.clockwise"
        )
    }
}
