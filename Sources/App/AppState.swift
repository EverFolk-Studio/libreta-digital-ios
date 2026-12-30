import Foundation
import Observation
import SwiftData
import WidgetKit

/// Estado global de la app y contenedor de servicios compartidos.
/// Todas las propiedades y servicios se usan en el MainActor.
@MainActor
@Observable
final class AppState {
    // MARK: - Preferencias observables

    var isDiscreetMode: Bool {
        didSet {
            guard oldValue != isDiscreetMode else { return }
            UserDefaults.standard.set(isDiscreetMode, forKey: AppStorageKeys.discreetMode)
        }
    }

    var isWidgetDiscreet: Bool {
        didSet {
            guard oldValue != isWidgetDiscreet else { return }
            UserDefaults.standard.set(isWidgetDiscreet, forKey: AppStorageKeys.widgetDiscreet)
            applyWidgetDiscreetSetting()
        }
    }

    var biometricEnabled: Bool {
        didSet {
            guard oldValue != biometricEnabled else { return }
            UserDefaults.standard.set(biometricEnabled, forKey: AppStorageKeys.biometricEnabled)
            if !biometricEnabled {
                isLocked = false
            }
        }
    }

    var isDemoModeEnabled: Bool {
        didSet {
            guard oldValue != isDemoModeEnabled else { return }
            UserDefaults.standard.set(isDemoModeEnabled, forKey: AppStorageKeys.demoModeEnabled)
        }
    }

    /// Categorización inteligente local (Apple Intelligence + fallback heurístico). Activa por defecto.
    var enableAICategorization: Bool {
        didSet {
            guard oldValue != enableAICategorization else { return }
            UserDefaults.standard.set(enableAICategorization, forKey: AppStorageKeys.enableAICategorization)
        }
    }

    /// Notificaciones locales (consentimientos, cobros importantes y presupuestos).
    var notificationsEnabled: Bool {
        didSet {
            guard oldValue != notificationsEnabled else { return }
            UserDefaults.standard.set(notificationsEnabled, forKey: AppStorageKeys.notificationsEnabled)
        }
    }

    /// Backup automático diario en iCloud Drive o, si no está disponible, en Documentos/Backups.
    var autoBackupEnabled: Bool {
        didSet {
            guard oldValue != autoBackupEnabled else { return }
            UserDefaults.standard.set(autoBackupEnabled, forKey: AppStorageKeys.autoBackupEnabled)
        }
    }

    /// Iluminación nocturna ambiental sobre las superficies de vidrio. Activa por defecto.
    var isNightAmbientEnabled: Bool {
        didSet {
            guard oldValue != isNightAmbientEnabled else { return }
            UserDefaults.standard.set(isNightAmbientEnabled, forKey: AppStorageKeys.nightAmbientEnabled)
        }
    }

    var isLocked: Bool = false

    // MARK: - Servicios

    @ObservationIgnored let keychain: KeychainService
    @ObservationIgnored let biometricService: BiometricAuthService
    @ObservationIgnored let authSessionManager: BankAuthSessionManager
    @ObservationIgnored let callbackRouter: AuthCallbackRouter
    @ObservationIgnored let backupService: BackupService
    @ObservationIgnored let notificationService: NotificationService
    let syncCoordinator: SyncCoordinator

    init(keychain: KeychainService = KeychainService()) {
        let defaults = UserDefaults.standard
        self.keychain = keychain
        self.isDiscreetMode = defaults.bool(forKey: AppStorageKeys.discreetMode)
        self.isWidgetDiscreet = SharedWidgetStore.load()?.isDiscreet
            ?? defaults.object(forKey: AppStorageKeys.widgetDiscreet) as? Bool
            ?? false
        self.biometricEnabled = defaults.bool(forKey: AppStorageKeys.biometricEnabled)
        self.isDemoModeEnabled = defaults.bool(forKey: AppStorageKeys.demoModeEnabled)
        self.enableAICategorization = defaults.object(forKey: AppStorageKeys.enableAICategorization) as? Bool
            ?? SmartCategorizer.defaultAIEnabled
        self.notificationsEnabled = defaults.bool(forKey: AppStorageKeys.notificationsEnabled)
        self.autoBackupEnabled = defaults.object(forKey: AppStorageKeys.autoBackupEnabled) as? Bool ?? true
        self.isNightAmbientEnabled = defaults.object(forKey: AppStorageKeys.nightAmbientEnabled) as? Bool ?? true
        self.syncCoordinator = SyncCoordinator(keychain: keychain)
        self.biometricService = BiometricAuthService()
        self.authSessionManager = BankAuthSessionManager()
        self.callbackRouter = AuthCallbackRouter()
        self.backupService = BackupService()
        self.notificationService = NotificationService.shared
        self.isLocked = defaults.bool(forKey: AppStorageKeys.biometricEnabled)
    }

    // MARK: - Bloqueo biométrico

    func lockIfNeeded() {
        guard biometricEnabled else { return }
        isLocked = true
    }

    /// Intenta desbloquear con Face ID / Touch ID o código del dispositivo.
    @discardableResult
    func unlock() async -> Bool {
        guard biometricEnabled else {
            isLocked = false
            return true
        }
        let success = await biometricService.authenticate()
        if success {
            isLocked = false
        }
        return success
    }

    // MARK: - Callbacks OAuth (libretadigital://callback)

    /// Punto de entrada de `onOpenURL`. Acepta `libretadigital://callback?...`.
    @discardableResult
    func handleIncomingURL(_ url: URL) -> Bool {
        guard BankAuthSessionManager.isValidCallbackURL(url) else { return false }
        callbackRouter.handle(url)
        _ = authSessionManager.handleIncomingURL(url)
        return true
    }

    // MARK: - Modo Demo

    func activateDemo(context: ModelContext) throws {
        try DemoDataSeeder.activateDemo(context: context)
        isDemoModeEnabled = true
        syncCoordinator.refreshWidgetSummary(context: context, isDiscreet: isWidgetDiscreet)
    }

    func removeDemoData(context: ModelContext) throws {
        try DemoDataSeeder.clearDemoData(context: context)
        isDemoModeEnabled = false
        try syncCoordinator.postProcess(context: context)
        syncCoordinator.refreshWidgetSummary(context: context, isDiscreet: isWidgetDiscreet)
    }

    // MARK: - Widget

    private func applyWidgetDiscreetSetting() {
        var summary = SharedWidgetStore.load() ?? .empty
        summary.isDiscreet = isWidgetDiscreet
        summary.updatedAt = .now
        SharedWidgetStore.save(summary)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedWidgetStore.widgetKind)
    }
}
