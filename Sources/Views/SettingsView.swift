import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Ajustes: privacidad, bancos conectados, Modo Demo, wizard de Enable Banking, reglas y backup local.
struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \BankConnection.aspspName) private var connections: [BankConnection]
    @Query(sort: [SortDescriptor(\Transaction.bookingDate, order: .reverse)]) private var transactions: [Transaction]
    @Query private var rules: [CategoryRule]

    @State private var viewModel = SettingsViewModel()

    // Wizard
    @State private var isShowingWizard = false
    @State private var wizardInitialSearch = ""

    // Diálogos
    @State private var pendingDisconnect: BankConnection?
    @State private var isConfirmingDemoActivation = false

    // Categorización con IA local
    @State private var isRecategorizingUncategorized = false

    // Backup
    @State private var isImportingBackup = false
    @State private var isExportingBackup = false
    @State private var isExportingCSV = false
    @State private var backupDocument: BackupJSONDocument?
    @State private var csvDocument: TransactionsCSVDocument?
    @State private var exportFileName = "hucha-backup"
    @State private var lastAutoBackupDate: Date?

    private var hasDemoConnections: Bool {
        connections.contains { $0.isDemo }
    }

    private var disconnectPresented: Binding<Bool> {
        Binding(
            get: { pendingDisconnect != nil },
            set: { newValue in
                if !newValue { pendingDisconnect = nil }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                messagesSection
                securitySection
                banksSection
                demoSection
                enableBankingSection
                rulesSection
                backupSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .huchaBackdrop()
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismissSettings() }
                }
            }
            .onAppear {
                viewModel.loadCredentials(keychain: appState.keychain)
                lastAutoBackupDate = appState.backupService.lastAutoBackupDate
            }
            .sheet(isPresented: $isShowingWizard) {
                EnableBankingWizardView(viewModel: viewModel, initialSearch: wizardInitialSearch)
            }
            .fileImporter(isPresented: $isImportingBackup, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
                handleBackupImport(result)
            }
            .fileExporter(
                isPresented: $isExportingBackup,
                document: backupDocument,
                contentType: .json,
                defaultFilename: exportFileName
            ) { result in
                handleExportResult(result, kind: "Backup JSON")
            }
            .fileExporter(
                isPresented: $isExportingCSV,
                document: csvDocument,
                contentType: .commaSeparatedText,
                defaultFilename: exportFileName
            ) { result in
                handleExportResult(result, kind: "CSV de movimientos")
            }
            .confirmationDialog(
                "¿Desconectar \(pendingDisconnect?.aspspName ?? "banco")?",
                isPresented: disconnectPresented,
                titleVisibility: .visible,
                presenting: pendingDisconnect
            ) { connection in
                Button("Desconectar", role: .destructive) {
                    viewModel.disconnect(
                        connection: connection,
                        keychain: appState.keychain,
                        appState: appState,
                        context: modelContext
                    )
                    pendingDisconnect = nil
                }
                Button("Cancelar", role: .cancel) {
                    pendingDisconnect = nil
                }
            } message: { connection in
                Text(
                    connection.isDemo
                        ? "Se eliminarán las cuentas y movimientos demo de este banco."
                        : "Se borrarán el token de sesión del Keychain y los datos locales de este banco. Podrás volver a conectarlo cuando quieras."
                )
            }
            .confirmationDialog(
                "¿Activar el Modo Demo?",
                isPresented: $isConfirmingDemoActivation,
                titleVisibility: .visible
            ) {
                Button("Cargar datos demo", role: .destructive) {
                    viewModel.activateDemo(appState: appState, context: modelContext)
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se borrarán los bancos, cuentas, movimientos, presupuestos y préstamos actuales de este iPhone y se sustituirán por datos de ejemplo españoles.")
            }
        }
    }

    private func dismissSettings() {
        viewModel.clearMessages()
        dismiss()
    }

    @Environment(\.dismiss) private var dismiss

    // MARK: - Mensajes

    @ViewBuilder
    private var messagesSection: some View {
        if let error = viewModel.errorMessage {
            Section {
                MessageBanner(text: error, style: .error)
            }
            .listRowBackground(Color.clear)
        }
        if let info = viewModel.infoMessage {
            Section {
                MessageBanner(text: info, style: .info)
            }
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Privacidad y seguridad

    private var securitySection: some View {
        Section {
            Toggle(isOn: biometricBinding) {
                Label("Bloquear con \(appState.biometricService.biometryDisplayName)", systemImage: appState.biometricService.availableKind.systemImage)
            }
            Toggle(isOn: discreetBinding) {
                Label("Modo discreto en la app", systemImage: "eye.slash.fill")
            }
            Toggle(isOn: widgetDiscreetBinding) {
                Label("Modo discreto en el widget", systemImage: "rectangle.dashed")
            }
            Toggle(isOn: notificationsBinding) {
                Label("Notificaciones locales", systemImage: "bell.badge.fill")
            }
            Toggle(isOn: nightAmbientBinding) {
                Label("Iluminación nocturna ambiental", systemImage: "moon.stars.fill")
            }
            Text("Simula luz ambiental nocturna sobre las superficies de vidrio.")
                .font(HuchaType.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("Privacidad y seguridad")
        } footer: {
            Text(biometricFootnote)
        }
    }

    private var nightAmbientBinding: Binding<Bool> {
        Binding(
            get: { appState.isNightAmbientEnabled },
            set: { appState.isNightAmbientEnabled = $0 }
        )
    }

    private var biometricFootnote: String {
        var text = "El modo discreto oculta todas las cifras de la app; el botón del ojo en Inicio lo activa o desactiva al instante. El widget tiene su propio interruptor. Las notificaciones locales avisan de consentimientos próximos a caducar, cobros importantes y presupuestos al 80 % o 100 %."
        if !appState.biometricService.isBiometricAvailable {
            text += " No se ha detectado biometría inscrita en este dispositivo: el bloqueo usará el código del iPhone si está configurado."
        }
        return text
    }

    private var biometricBinding: Binding<Bool> {
        Binding(
            get: { appState.biometricEnabled },
            set: { newValue in
                appState.biometricEnabled = newValue
                if newValue {
                    viewModel.infoMessage = "Bloqueo activado: al volver a abrir Libreta Digital se pedirá \(appState.biometricService.biometryDisplayName) o el código del iPhone."
                }
            }
        )
    }

    private var discreetBinding: Binding<Bool> {
        Binding(
            get: { appState.isDiscreetMode },
            set: { appState.isDiscreetMode = $0 }
        )
    }

    private var widgetDiscreetBinding: Binding<Bool> {
        Binding(
            get: { appState.isWidgetDiscreet },
            set: { newValue in
                appState.isWidgetDiscreet = newValue
                appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: newValue)
            }
        )
    }

    private var notificationsBinding: Binding<Bool> {
        Binding(
            get: { appState.notificationsEnabled },
            set: { newValue in
                appState.notificationsEnabled = newValue
                Task { @MainActor in
                    if newValue {
                        let granted = await appState.notificationService.requestAuthorization()
                        guard granted else {
                            appState.notificationsEnabled = false
                            viewModel.errorMessage = "No se ha concedido permiso para notificaciones. Actívalo en Ajustes de iOS > Libreta Digital > Notificaciones."
                            await appState.notificationService.rescheduleFromContext(
                                context: modelContext,
                                enabled: false
                            )
                            return
                        }
                    }
                    await appState.notificationService.rescheduleFromContext(
                        context: modelContext,
                        enabled: appState.notificationsEnabled
                    )
                }
            }
        )
    }

    private var autoBackupBinding: Binding<Bool> {
        Binding(
            get: { appState.autoBackupEnabled },
            set: { newValue in
                appState.autoBackupEnabled = newValue
                guard newValue else { return }
                do {
                    let url = try appState.backupService.performAutoBackupIfNeeded(
                        context: modelContext,
                        force: true
                    )
                    lastAutoBackupDate = appState.backupService.lastAutoBackupDate
                    if let url {
                        viewModel.infoMessage = "Backup automático guardado como «\(url.lastPathComponent)»."
                    }
                } catch {
                    viewModel.errorMessage = "No se pudo crear el backup automático: \(error.localizedDescription)"
                }
            }
        )
    }

    // MARK: - Bancos conectados

    private var banksSection: some View {
        Section {
            if connections.isEmpty {
                Text("Todavía no hay bancos conectados. Usa el Modo Demo para probar la app o configura Enable Banking.")
                    .font(HuchaType.body)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(connections, id: \.id) { connection in
                    bankRow(connection)
                }
            }
        } header: {
            Text("Bancos conectados")
        } footer: {
            Text("Libreta Digital solo solicita acceso de lectura (AISP): saldos y movimientos. Nunca inicia pagos ni almacena claves bancarias.")
        }
    }

    private func bankRow(_ connection: BankConnection) -> some View {
        HStack(alignment: .center, spacing: HuchaGrid.sm) {
            BankLogoView(bankName: connection.aspspName, size: 34)

            VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                Text(connection.aspspName)
                    .font(HuchaType.body(.semibold))
                    .lineLimit(1)
                Text(bankSubtitle(connection))
                    .font(HuchaType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: HuchaGrid.xs)

            ConsentBadge(status: connection.consentStatus)

            Menu {
                if !connection.isDemo {
                    Button {
                        wizardInitialSearch = connection.aspspName
                        isShowingWizard = true
                    } label: {
                        Label("Reautorizar", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                Button(role: .destructive) {
                    pendingDisconnect = connection
                } label: {
                    Label(connection.isDemo ? "Quitar demo" : "Desconectar", systemImage: "xmark.circle")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(HuchaType.title)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Opciones de \(connection.aspspName)")
        }
        .padding(.vertical, HuchaGrid.micro)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                pendingDisconnect = connection
            } label: {
                Label(connection.isDemo ? "Quitar" : "Desconectar", systemImage: "trash")
            }
        }
    }

    private func bankSubtitle(_ connection: BankConnection) -> String {
        let accountCount = connection.accounts.count
        let prefix = connection.isDemo ? "Demo" : "\(accountCount) \(accountCount == 1 ? "cuenta" : "cuentas")"
        return "\(prefix) · \(HuchaFormat.syncLabel(connection.lastSyncedAt))"
    }

    // MARK: - Modo Demo

    private var demoSection: some View {
        Section {
            if hasDemoConnections {
                Label("Modo Demo activo", systemImage: "checkmark.seal.fill")
                    .font(HuchaType.body(.medium))
                    .foregroundStyle(Color.huchaIncome)
                Button(role: .destructive) {
                    viewModel.removeDemoData(appState: appState, context: modelContext)
                } label: {
                    Label("Borrar datos demo", systemImage: "trash")
                }
            } else {
                Button {
                    isConfirmingDemoActivation = true
                } label: {
                    Label("Activar Modo Demo", systemImage: "sparkles")
                }
            }
        } header: {
            Text("Modo Demo")
        } footer: {
            Text("Carga 3 bancos ficticios (BBVA, CaixaBank e ING), 7 cuentas, 14 meses de movimientos, suscripciones, presupuestos, traspasos internos y préstamos. No necesita credenciales ni red. Al activarlo se sustituyen los datos actuales.")
        }
    }

    // MARK: - Enable Banking

    private var enableBankingSection: some View {
        Section {
            LabeledContent("Credenciales") {
                Text(viewModel.hasSavedCredentials ? "Guardadas en Keychain" : "Sin configurar")
                    .font(HuchaType.body(.semibold))
                    .foregroundStyle(viewModel.hasSavedCredentials ? Color.huchaIncome : Color.secondary)
            }
            Button {
                wizardInitialSearch = ""
                isShowingWizard = true
            } label: {
                Label(
                    viewModel.hasSavedCredentials ? "Gestionar Enable Banking y conectar banco" : "Configurar Enable Banking",
                    systemImage: "key.fill"
                )
            }
        } header: {
            Text("Enable Banking · Open Banking PSD2")
        } footer: {
            Text("La clave privada .pem y el Application ID se guardan cifrados en el Keychain. Los JWT RS256 se firman localmente con Security; no hay servidor intermedio.")
        }
    }

    // MARK: - Reglas de categorización

    private var aiCategorizationBinding: Binding<Bool> {
        Binding(
            get: { appState.enableAICategorization },
            set: { newValue in
                appState.enableAICategorization = newValue
                viewModel.setAICategorizationEnabled(newValue)
            }
        )
    }

    private var rulesSection: some View {
        Section {
            NavigationLink {
                CategoryRulesView(viewModel: viewModel)
            } label: {
                HStack {
                    Label("Reglas de categorización", systemImage: "tag.fill")
                    Spacer()
                    Text("\(rules.count)")
                        .font(HuchaType.body(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Toggle(isOn: aiCategorizationBinding) {
                Label("Categorización con IA local (Apple Intelligence)", systemImage: "sparkles")
            }
            HStack(spacing: HuchaGrid.xs) {
                Text("Apple Intelligence")
                Spacer(minLength: HuchaGrid.xs)
                HStack(spacing: HuchaGrid.micro) {
                    Image(systemName: viewModel.aiAvailabilitySystemImage)
                    Text(viewModel.aiAvailabilityLabel)
                }
                .font(HuchaType.caption(.semibold))
                .foregroundStyle(viewModel.isAppleIntelligenceAvailable ? Color.huchaIncome : Color.secondary)
                .multilineTextAlignment(.trailing)
            }
            Button {
                Task {
                    isRecategorizingUncategorized = true
                    defer { isRecategorizingUncategorized = false }
                    await viewModel.recategorizeUncategorized(
                        context: modelContext,
                        enableAI: appState.enableAICategorization
                    )
                }
            } label: {
                Label(
                    isRecategorizingUncategorized ? "Recategorizando…" : "Recategorizar sin categoría",
                    systemImage: "wand.and.stars"
                )
            }
            .disabled(isRecategorizingUncategorized)
            Button {
                viewModel.reapplyRules(context: modelContext)
            } label: {
                Label("Reaplicar reglas a los movimientos", systemImage: "arrow.clockwise")
            }
            Button {
                viewModel.restoreDefaultRules(context: modelContext)
            } label: {
                Label("Restaurar reglas predeterminadas", systemImage: "arrow.uturn.backward")
            }
        } header: {
            Text("Categorización automática")
        } footer: {
            Text("Primero se aplican siempre tus reglas y palabras clave locales. Solo si el resultado es «Otros» y la IA local está activada, Libreta Digital intenta clasificar con Apple Intelligence en el dispositivo o, si no está disponible, con un clasificador heurístico local. Nada sale de tu iPhone.")
        }
    }

    // MARK: - Backup local

    private var backupSection: some View {
        Section {
            Toggle(isOn: autoBackupBinding) {
                Label("Backup automático diario", systemImage: "clock.arrow.circlepath")
            }
            LabeledContent("Último backup automático") {
                Text(lastAutoBackupDate.map { "\(HuchaFormat.dayMonthYear($0)), \(HuchaFormat.time($0))" } ?? "Todavía no hay")
                    .font(HuchaType.body(.semibold))
                    .foregroundStyle(.secondary)
            }
            Button {
                prepareBackupExport()
            } label: {
                Label("Exportar backup (JSON)", systemImage: "square.and.arrow.up")
            }
            Button {
                prepareCSVExport()
            } label: {
                Label("Exportar movimientos (CSV)", systemImage: "tablecells")
            }
            Button {
                isImportingBackup = true
            } label: {
                Label("Importar backup (JSON)", systemImage: "square.and.arrow.down")
            }
        } header: {
            Text("Backup local")
        } footer: {
            Text("El backup automático guarda «libretadigital-autobackup.json» una vez al día en iCloud Drive o, si no está disponible, en Documentos/Backups (visible en la app Archivos). El JSON incluye reglas de categorización, presupuestos y préstamos manuales. El CSV incluye todos los movimientos con fecha, comercio, importe, categoría, cuenta y banco. Se guardan donde tú elijas dentro de Archivos.")
        }
    }

    private func prepareBackupExport() {
        viewModel.clearMessages()
        do {
            let data = try appState.backupService.exportJSON(context: modelContext)
            backupDocument = BackupJSONDocument(data: data)
            exportFileName = "libretadigital-backup-\(HuchaFormat.isoDay(.now))"
            isExportingBackup = true
        } catch {
            viewModel.errorMessage = "No se pudo preparar el backup: \(error.localizedDescription)"
        }
    }

    private func prepareCSVExport() {
        viewModel.clearMessages()
        guard !transactions.isEmpty else {
            viewModel.errorMessage = "No hay movimientos que exportar. Conecta un banco o activa el Modo Demo."
            return
        }
        let csv = appState.backupService.makeCSV(transactions: transactions)
        csvDocument = TransactionsCSVDocument(csv: csv)
        exportFileName = "libretadigital-movimientos-\(HuchaFormat.isoDay(.now))"
        isExportingCSV = true
    }

    private func handleBackupImport(_ result: Result<[URL], Error>) {
        viewModel.clearMessages()
        do {
            guard let url = try result.get().first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
            }
            let data = try Data(contentsOf: url)
            let summary = try appState.backupService.importJSON(data, context: modelContext)
            try? appState.syncCoordinator.postProcess(context: modelContext)
            appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
            viewModel.infoMessage = "Backup «\(url.lastPathComponent)» importado. \(summary.summaryText)"
        } catch {
            viewModel.errorMessage = "No se pudo importar el backup: \(error.localizedDescription)"
        }
    }

    private func handleExportResult(_ result: Result<URL, Error>, kind: String) {
        switch result {
        case .success(let url):
            viewModel.errorMessage = nil
            viewModel.infoMessage = "\(kind) exportado como «\(url.lastPathComponent)»."
        case .failure(let error):
            let nsError = error as NSError
            if nsError.code == NSUserCancelledError { return }
            viewModel.errorMessage = "No se pudo exportar el \(kind.lowercased()): \(error.localizedDescription)"
        }
    }

    // MARK: - Acerca de

    private var aboutSection: some View {
        Section {
            LabeledContent("Versión", value: "1.0.0 (21)")
            LabeledContent("Modo de acceso", value: "Solo lectura (AISP)")
            LabeledContent("Servidor propio", value: "Ninguno")
            LabeledContent("Datos", value: "Solo en este iPhone")
        } header: {
            Text("Acerca de Libreta Digital")
        } footer: {
            Text("Libreta Digital es una app nativa de finanzas personales: SwiftUI, SwiftData, WidgetKit y Enable Banking. Tus datos financieros se guardan en el dispositivo y el widget solo recibe un resumen agregado sin claves ni tokens.")
        }
    }
}
