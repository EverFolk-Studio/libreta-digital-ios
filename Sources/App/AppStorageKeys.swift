import Foundation

/// Claves de `UserDefaults` estándar para preferencias locales de la app.
enum AppStorageKeys {
    static let discreetMode = "libretadigital.settings.discreetMode"
    static let widgetDiscreet = "libretadigital.settings.widgetDiscreet"
    static let biometricEnabled = "libretadigital.settings.biometricEnabled"
    static let demoModeEnabled = "libretadigital.settings.demoMode"
    static let defaultRulesSeeded = "libretadigital.settings.defaultRulesSeeded"
    static let enableAICategorization = "libretadigital.settings.enableAICategorization"
    static let notificationsEnabled = "libretadigital.settings.notificationsEnabled"
    static let autoBackupEnabled = "libretadigital.settings.autoBackupEnabled"
    static let nightAmbientEnabled = "isNightAmbientEnabled"
    static let lastAutoBackupDate = "libretadigital.backup.lastAutoDate"
    static let pendingSyncFromShortcut = "libretadigital.shortcut.pendingSync"
}
