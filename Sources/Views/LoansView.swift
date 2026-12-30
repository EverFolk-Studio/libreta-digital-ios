import SwiftData
import SwiftUI

/// Préstamos y deudas: apartado independiente de la liquidez diaria.
/// Soporta préstamos/tarjetas PSD2 automáticos y préstamos manuales vinculados a cuotas bancarias.
struct LoansView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query private var loans: [Loan]
    @Query(sort: [SortDescriptor(\Transaction.bookingDate, order: .reverse)]) private var transactions: [Transaction]

    @Binding var isShowingSettings: Bool

    @State private var viewModel = LoansViewModel()

    private var isDiscreet: Bool { appState.isDiscreetMode }
    private var sortedLoans: [Loan] { viewModel.sortedLoans(loans) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: HuchaGrid.md) {
                    let showsMainMessages = !viewModel.isPresentingEditor && !viewModel.isPresentingPaymentPicker
                    if showsMainMessages, let error = viewModel.errorMessage {
                        MessageBanner(text: error, style: .error)
                    }
                    if showsMainMessages, let info = viewModel.infoMessage {
                        HStack(alignment: .top, spacing: HuchaGrid.xs) {
                            MessageBanner(text: info, style: .info)
                        }
                    }

                    if loans.isEmpty {
                        emptyStateCard
                    } else {
                        summaryCard

                        HStack(alignment: .center) {
                            SectionHeader(title: "Tus préstamos", subtitle: "\(loans.count) \(loans.count == 1 ? "préstamo o deuda" : "préstamos y deudas")")
                            Button {
                                viewModel.beginCreating()
                            } label: {
                                Label("Añadir", systemImage: "plus.circle.fill")
                                    .font(HuchaType.body(.semibold))
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Añadir préstamo manual")
                        }

                        ForEach(sortedLoans, id: \.id) { loan in
                            LoanCard(
                                loan: loan,
                                isDiscreet: isDiscreet,
                                onEdit: {
                                    viewModel.infoMessage = nil
                                    viewModel.beginEditing(loan)
                                },
                                onPickPayments: {
                                    viewModel.infoMessage = nil
                                    viewModel.beginSelectingPayments(for: loan)
                                },
                                onAutoLink: {
                                    viewModel.autoLink(loan: loan, among: transactions, context: modelContext)
                                },
                                onDelete: {
                                    viewModel.clearMessages()
                                    viewModel.deleteLoan(loan, context: modelContext)
                                }
                            )
                        }
                    }

                    infoFooter
                }
                .padding(.horizontal, HuchaGrid.sm)
                .padding(.top, HuchaGrid.xs)
                .padding(.bottom, HuchaGrid.lg)
            }
            .huchaBackdrop()
            .navigationTitle("Préstamos")
            .settingsToolbar(isShowingSettings: $isShowingSettings)
            .refreshable {
                await appState.syncCoordinator.syncAll(context: modelContext, reason: .manual)
                appState.syncCoordinator.refreshWidgetSummary(context: modelContext, isDiscreet: appState.isWidgetDiscreet)
            }
            .sheet(isPresented: $viewModel.isPresentingEditor) {
                LoanEditorView(viewModel: viewModel, loans: loans, transactions: transactions)
            }
            .sheet(isPresented: $viewModel.isPresentingPaymentPicker) {
                if let loan = loans.first(where: { $0.id == viewModel.pickerLoanID }) {
                    LoanPaymentPickerView(viewModel: viewModel, loan: loan, transactions: transactions)
                }
            }
        }
    }

    // MARK: - Estado vacío

    private var emptyStateCard: some View {
        VStack(spacing: HuchaGrid.sm) {
            EmptyStateView(
                systemImage: "building.columns.fill",
                title: "Sin préstamos ni deudas registrados",
                message: "Los préstamos y tarjetas que tu banco exponga por PSD2 aparecerán aquí automáticamente. Para hipotecas o préstamos personales, créalos a mano y vincula sus cuotas bancarias."
            )
            Button {
                viewModel.beginCreating()
            } label: {
                Label("Añadir préstamo manual", systemImage: "plus")
                    .font(HuchaType.body(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .huchaCard()
    }

    // MARK: - Resumen

    private var summaryCard: some View {
        let totalDebt = viewModel.totalDebt(loans)
        let totalMonthly = viewModel.totalMonthly(loans)
        let next = viewModel.nextPayment(loans)
        let activeCount = loans.filter { !$0.summary.isPaidOff }.count

        return VStack(alignment: .leading, spacing: HuchaGrid.sm) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                    Text(HuchaFormat.currency(totalDebt, masked: isDiscreet))
                        .font(HuchaType.hero)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("Deuda pendiente total")
                        .font(HuchaType.body(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: HuchaGrid.micro) {
                    Text(HuchaFormat.currency(totalMonthly, masked: isDiscreet))
                        .font(HuchaType.body(.bold))
                        .monospacedDigit()
                    Text("Cuota mensual")
                        .font(HuchaType.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: HuchaGrid.xs) {
                statPill(title: "Activos", value: "\(activeCount)", symbol: "chart.line.downtrend.xyz", tint: .huchaAccent)
                statPill(
                    title: "Próxima cuota",
                    value: next.map { HuchaFormat.upcomingLabel($0.date) } ?? "Sin cuotas",
                    symbol: "calendar.badge.clock",
                    tint: next != nil ? .huchaWarning : .secondary
                )
            }

            if let next {
                Divider()
                HStack(alignment: .center, spacing: HuchaGrid.sm) {
                    if next.loan.lender.isEmpty {
                        Image(systemName: LoanCard.iconName(for: next.loan))
                            .font(HuchaType.body(.semibold))
                            .foregroundStyle(Color.huchaAccent)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.huchaAccent.opacity(0.12)))
                    } else {
                        BankLogoView(bankName: next.loan.lender, size: 32)
                    }
                    VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                        Text(next.loan.name)
                            .font(HuchaType.body(.semibold))
                        Text("\(HuchaFormat.fullDate(next.date)) · \(HuchaFormat.currency(next.loan.summary.monthlyPayment, masked: isDiscreet))")
                            .font(HuchaType.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .huchaCard(padding: HuchaGrid.md, cornerRadius: HuchaGrid.heroRadius, elevated: true)
    }

    private func statPill(title: String, value: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: HuchaGrid.xs) {
            Image(systemName: symbol)
                .font(HuchaType.body(.semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                Text(title)
                    .font(HuchaType.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(HuchaType.body(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .padding(HuchaGrid.xs)
        .frame(maxWidth: .infinity)
        .huchaGlassInset(cornerRadius: HuchaGrid.cardRadius)
    }

    private var infoFooter: some View {
        VStack(alignment: .leading, spacing: HuchaGrid.xs) {
            Label("Cómo funciona la amortización", systemImage: "function")
                .font(HuchaType.body(.semibold))
                .foregroundStyle(.secondary)
            Text("Cada cuota vinculada se reparte entre intereses del periodo (capital pendiente × interés anual ÷ 12) y amortización de capital. El capital pendiente y las cuotas restantes se recalculan solos con cada nueva cuota que entre por el banco.")
                .font(HuchaType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, HuchaGrid.xs)
        .padding(.top, HuchaGrid.micro)
    }
}

// MARK: - Tarjeta de préstamo

struct LoanCard: View {
    let loan: Loan
    let isDiscreet: Bool
    let onEdit: () -> Void
    let onPickPayments: () -> Void
    let onAutoLink: () -> Void
    let onDelete: () -> Void

    static func iconName(for loan: Loan) -> String {
        let key = [loan.name, loan.lender].joined(separator: " ").foldedForMatching
        if key.contains("hipoteca") || key.contains("vivienda") || key.contains("casa") { return "house.fill" }
        if key.contains("coche") || key.contains("auto") || key.contains("vehiculo") || key.contains("moto") { return "car.fill" }
        if key.contains("tarjeta") || key.contains("visa") || key.contains("mastercard") || key.contains("credito") { return "creditcard.fill" }
        if key.contains("estudio") || key.contains("universidad") || key.contains("formacion") { return "graduationcap.fill" }
        if key.contains("personal") { return "person.fill" }
        return "building.columns.fill"
    }

    var body: some View {
        let summary = loan.summary
        VStack(alignment: .leading, spacing: HuchaGrid.sm) {
            header

            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                    Text("Capital pendiente")
                        .font(HuchaType.caption)
                        .foregroundStyle(.secondary)
                    Text(HuchaFormat.currency(summary.effectiveOutstandingPrincipal, masked: isDiscreet))
                        .font(HuchaType.title(.bold))
                        .monospacedDigit()
                        .foregroundStyle(summary.isPaidOff ? Color.huchaIncome : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: HuchaGrid.xs)
                VStack(alignment: .trailing, spacing: HuchaGrid.micro) {
                    Text("Capital inicial")
                        .font(HuchaType.caption)
                        .foregroundStyle(.secondary)
                    Text(HuchaFormat.currency(summary.initialOutstandingPrincipal, masked: isDiscreet))
                        .font(HuchaType.caption(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if summary.totalInstallments > 0 {
                progressSection(summary)
            }

            if loan.isAutoLinked {
                Label("Dato expuesto por tu banco (PSD2). Se actualiza en cada sincronización.", systemImage: "building.columns.fill")
                    .font(HuchaType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: HuchaGrid.xs) {
                    statChip(
                        title: "Cuota",
                        value: summary.monthlyPayment > 0 ? HuchaFormat.currency(summary.monthlyPayment, masked: isDiscreet) : "—",
                        symbol: "calendar"
                    )
                    statChip(
                        title: "Próximo pago",
                        value: summary.isPaidOff ? "Pagado" : (summary.nextPaymentDate.map { HuchaFormat.dayMonthYear($0) } ?? "—"),
                        symbol: "calendar.badge.clock"
                    )
                    statChip(
                        title: "Interés anual",
                        value: loan.annualInterestRate > 0 ? "\(HuchaFormat.percent(loan.annualInterestRate / 100, decimals: 2))" : "—",
                        symbol: "percent"
                    )
                }

                if !loan.linkedInstallments.isEmpty {
                    linkedSummary
                }

                Divider()

                HStack(spacing: HuchaGrid.sm) {
                    Button(action: onPickPayments) {
                        Label("Vincular cuotas", systemImage: "link")
                            .font(HuchaType.caption(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(action: onAutoLink) {
                        Label("Auto-vincular", systemImage: "wand.and.stars")
                            .font(HuchaType.caption(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer(minLength: 0)
                }
            }
        }
        .huchaCard()
    }

    private var header: some View {
        HStack(alignment: .top, spacing: HuchaGrid.sm) {
            Image(systemName: Self.iconName(for: loan))
                .font(HuchaType.title(.semibold))
                .foregroundStyle(Color.huchaAccent)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: HuchaGrid.cardRadius, style: .continuous)
                        .fill(Color.huchaAccent.opacity(0.12))
                )

            VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                Text(loan.name)
                    .font(HuchaType.title)
                    .lineLimit(2)
                if loan.lender.isEmpty {
                    Text("Entidad sin indicar")
                        .font(HuchaType.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    HStack(spacing: HuchaGrid.xs) {
                        BankLogoView(bankName: loan.lender, size: 20)
                        Text(loan.lender)
                            .font(HuchaType.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                HStack(spacing: HuchaGrid.xs) {
                    tag(
                        loan.isAutoLinked ? "PSD2 automático" : "Manual",
                        symbol: loan.isAutoLinked ? "building.columns.fill" : "hand.tap.fill",
                        tint: loan.isAutoLinked ? .huchaAccent : .huchaIncome
                    )
                    if loan.summary.isPaidOff {
                        tag("Pagado", symbol: "checkmark.seal.fill", tint: .huchaIncome)
                    }
                }
            }

            Spacer(minLength: HuchaGrid.micro)

            Menu {
                if !loan.isAutoLinked {
                    Button(action: onEdit) {
                        Label("Editar préstamo", systemImage: "pencil")
                    }
                    Button(action: onPickPayments) {
                        Label("Gestionar cuotas vinculadas", systemImage: "link")
                    }
                    Divider()
                }
                Button(role: .destructive, action: onDelete) {
                    Label("Eliminar", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(HuchaType.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Opciones de \(loan.name)")
        }
    }

    private func tag(_ text: String, symbol: String, tint: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(HuchaType.caption(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, HuchaGrid.xs)
            .padding(.vertical, HuchaGrid.micro)
            .background(Capsule().fill(tint.opacity(0.13)))
    }

    private func progressSection(_ summary: LoanSummary) -> some View {
        VStack(alignment: .leading, spacing: HuchaGrid.xs) {
            HStack(spacing: HuchaGrid.xs) {
                Text(progressLine(summary))
                    .font(HuchaType.caption(.medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: HuchaGrid.micro)
                Text("\(summary.progressPercent) %")
                    .font(HuchaType.caption(.bold))
                    .monospacedDigit()
                    .foregroundStyle(summary.isPaidOff ? Color.huchaIncome : Color.huchaAccent)
            }
            ProgressView(value: summary.progress)
                .tint(summary.isPaidOff ? Color.huchaIncome : Color.huchaAccent)
                .scaleEffect(x: 1, y: 1.6, anchor: .center)
        }
    }

    private func progressLine(_ summary: LoanSummary) -> String {
        if summary.isPaidOff { return "Préstamo pagado por completo" }
        var text = "\(summary.paidInstallments) de \(summary.totalInstallments) cuotas pagadas"
        if summary.remainingInstallments > 0 {
            text += " · quedan \(summary.remainingInstallments)"
        }
        return text
    }

    private func statChip(title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: HuchaGrid.micro) {
            Label(title, systemImage: symbol)
                .font(HuchaType.caption(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(HuchaType.body(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(HuchaGrid.xs)
        .background(
            RoundedRectangle(cornerRadius: HuchaGrid.cardRadius, style: .continuous)
                .fill(Color.huchaTertiarySurface)
        )
    }

    private var linkedSummary: some View {
        let installments = loan.linkedInstallments
        let last = installments.last
        let count = installments.count
        let totalPaid = installments.reduce(Decimal.zero) { $0 + $1.amount.absoluteValue }.roundedMoney()
        return HStack(spacing: HuchaGrid.xs) {
            Image(systemName: "link")
                .font(HuchaType.caption(.semibold))
                .foregroundStyle(Color.huchaAccent)
            VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                Text("\(count) \(count == 1 ? "cuota bancaria vinculada" : "cuotas bancarias vinculadas")")
                    .font(HuchaType.caption(.semibold))
                Text("Última: \(last.map { HuchaFormat.dayMonthYear($0.bookingDate) } ?? "—") · Total pagado \(HuchaFormat.currency(totalPaid, masked: isDiscreet))")
                    .font(HuchaType.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(HuchaGrid.xs)
        .background(
            RoundedRectangle(cornerRadius: HuchaGrid.cardRadius, style: .continuous)
                .fill(Color.huchaAccent.opacity(0.08))
        )
    }
}

// MARK: - Editor de préstamo

struct LoanEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var viewModel: LoansViewModel
    let loans: [Loan]
    let transactions: [Transaction]

    private var isEditing: Bool { viewModel.editingLoanID != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section("Datos del préstamo") {
                    TextField("Nombre (p. ej., Hipoteca Vivienda)", text: $viewModel.name)
                        .textInputAutocapitalization(.sentences)
                    HStack(spacing: HuchaGrid.sm) {
                        if !viewModel.lender.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            BankLogoView(bankName: viewModel.lender, size: 24)
                        }
                        TextField("Entidad (p. ej., CaixaBank)", text: $viewModel.lender)
                            .textInputAutocapitalization(.words)
                    }
                }

                Section {
                    amountField(title: "Capital pendiente", placeholder: "0,00", text: $viewModel.outstandingText)
                    amountField(title: "Capital inicial (opcional)", placeholder: "Igual al pendiente", text: $viewModel.initialText)
                    amountField(title: "Cuota mensual", placeholder: "0,00", text: $viewModel.monthlyPaymentText)
                    HStack {
                        Text("Interés anual")
                        Spacer()
                        TextField("0,0", text: $viewModel.interestText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(maxWidth: 110)
                        Text("%")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Importes")
                } footer: {
                    Text("El capital inicial solo se usa como referencia visual. Si lo dejas vacío se toma el capital pendiente. La cuota y el interés permiten calcular la parte de intereses y las cuotas restantes.")
                }

                Section {
                    DatePicker("Fecha de inicio", selection: $viewModel.startDate, displayedComponents: .date)
                    Toggle("Tiene fecha de fin", isOn: $viewModel.hasEndDate.animation())
                    if viewModel.hasEndDate {
                        DatePicker(
                            "Fecha de fin",
                            selection: $viewModel.endDate,
                            in: viewModel.startDate...,
                            displayedComponents: .date
                        )
                    }
                } header: {
                    Text("Fechas")
                } footer: {
                    Text("Con fecha de fin, las cuotas restantes se calculan como los meses que faltan hasta ella. Sin fecha de fin se estiman a partir del capital pendiente y la cuota.")
                }
                .onChange(of: viewModel.startDate) { _, newValue in
                    if viewModel.endDate < newValue {
                        viewModel.endDate = newValue
                    }
                }

                if let error = viewModel.errorMessage {
                    Section {
                        MessageBanner(text: error, style: .error)
                    }
                    .listRowBackground(Color.clear)
                }

                if !isEditing {
                    Section {
                        Label("Al guardar se vincularán automáticamente las cuotas bancarias compatibles por importe, fechas y entidad. Después podrás ajustarlas a mano.", systemImage: "link")
                            .font(HuchaType.caption)
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(isEditing ? "Editar préstamo" : "Nuevo préstamo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { viewModel.cancelEditor() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        viewModel.saveLoan(loans: loans, transactions: transactions, context: modelContext)
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func amountField(title: String, placeholder: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(placeholder, text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 150)
            Text("€")
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Selector de cuotas

struct LoanPaymentPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var viewModel: LoansViewModel
    let loan: Loan
    let transactions: [Transaction]

    private var candidates: [Transaction] {
        viewModel.filteredPickerTransactions(viewModel.candidatePayments(for: loan, among: transactions))
    }

    private var others: [Transaction] {
        viewModel.filteredPickerTransactions(viewModel.otherUnlinkedPayments(for: loan, among: transactions))
    }

    private var linked: [Transaction] {
        viewModel.filteredPickerTransactions(Array(loan.linkedInstallments.reversed()))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: HuchaGrid.sm) {
                        Image(systemName: LoanCard.iconName(for: loan))
                            .foregroundStyle(Color.huchaAccent)
                        VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                            Text(loan.name)
                                .font(HuchaType.body(.semibold))
                            Text("\(loan.lender) · Cuota de referencia \(loan.monthlyPayment > 0 ? HuchaFormat.currency(loan.monthlyPayment) : "sin definir")")
                                .font(HuchaType.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                }

                if let info = viewModel.infoMessage {
                    Section {
                        MessageBanner(text: info, style: .info)
                    }
                    .listRowBackground(Color.clear)
                }
                if let error = viewModel.errorMessage {
                    Section {
                        MessageBanner(text: error, style: .error)
                    }
                    .listRowBackground(Color.clear)
                }

                Section {
                    if candidates.isEmpty {
                        Text("No hay cuotas candidatas sin vincular. Prueba a ampliar la búsqueda o vincúlalas desde «Otros cargos recientes».")
                            .font(HuchaType.body)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(candidates, id: \.id) { transaction in
                            paymentRow(transaction, isLinked: false)
                        }
                    }
                } header: {
                    Text("Cuotas candidatas (\(candidates.count))")
                } footer: {
                    Text("Candidatas = cargos con importe similar a la cuota, dentro de las fechas del préstamo y con la entidad o palabras como «hipoteca», «préstamo» o «cuota».")
                }

                if !linked.isEmpty {
                    Section {
                        ForEach(linked, id: \.id) { transaction in
                            HStack(spacing: HuchaGrid.xs) {
                                TransactionRow(transaction: transaction, showsContext: true)
                                Button(role: .destructive) {
                                    viewModel.unlink(transaction, from: loan, context: modelContext)
                                    viewModel.infoMessage = "Cuota desvinculada. La amortización se ha recalculado."
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(HuchaType.title)
                                        .foregroundStyle(Color.huchaExpense)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Desvincular cuota del \(HuchaFormat.dayMonthYear(transaction.bookingDate))")
                            }
                        }
                    } header: {
                        Text("Vinculadas a este préstamo (\(linked.count))")
                    } footer: {
                        Text("Al desvincular una cuota, el capital pendiente y las cuotas restantes se recalculan automáticamente.")
                    }
                }

                Section {
                    if others.isEmpty {
                        Text(viewModel.paymentSearchText.isEmpty ? "No hay más cargos recientes sin vincular." : "Ningún otro cargo coincide con la búsqueda.")
                            .font(HuchaType.body)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(others, id: \.id) { transaction in
                            paymentRow(transaction, isLinked: false)
                        }
                    }
                } header: {
                    Text("Otros cargos recientes")
                } footer: {
                    Text("Si tu cuota no aparece entre las candidatas, puedes vincularla manualmente desde aquí.")
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $viewModel.paymentSearchText, prompt: "Buscar movimiento")
            .navigationTitle("Vincular cuotas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { viewModel.cancelSelectingPayments() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Auto-vincular") {
                        viewModel.autoLink(loan: loan, among: transactions, context: modelContext)
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func paymentRow(_ transaction: Transaction, isLinked: Bool) -> some View {
        HStack(spacing: HuchaGrid.xs) {
            TransactionRow(transaction: transaction, showsContext: true)
            Button {
                if viewModel.link(transaction, to: loan, context: modelContext) {
                    viewModel.infoMessage = "Cuota del \(HuchaFormat.dayMonthYear(transaction.bookingDate)) vinculada. La amortización se ha recalculado."
                }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(HuchaType.title)
                    .foregroundStyle(Color.huchaAccent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Vincular cuota del \(HuchaFormat.dayMonthYear(transaction.bookingDate))")
        }
    }
}
