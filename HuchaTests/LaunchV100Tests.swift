import Foundation
import SwiftData
import Testing
import UserNotifications
@testable import Hucha

@Suite("Lanzamiento v1.0.0", .serialized)
@MainActor
struct LaunchV100Tests {

    // MARK: - 1. Movimientos excluidos de estadísticas

    @Test("Transaction.isExcludedFromStats se excluye de resumen, categorías y comparativa")
    func excludedTransactionsAreIgnoredInStats() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta Corriente")
        let june10 = TestCalendar.date(2026, 6, 10)

        let normalExpense = TestStore.addTransaction(
            context: context,
            account: account,
            amount: TestCalendar.decimal("-50.00"),
            merchant: "Mercadona",
            date: june10,
            category: .groceries
        )
        let excludedExpense = TestStore.addTransaction(
            context: context,
            account: account,
            amount: TestCalendar.decimal("-30.00"),
            merchant: "Cena compartida",
            date: june10,
            category: .dining
        )
        excludedExpense.isExcludedFromStats = true

        let normalIncome = TestStore.addTransaction(
            context: context,
            account: account,
            amount: TestCalendar.decimal("100.00"),
            merchant: "Nómina",
            date: june10,
            category: .income
        )
        let excludedIncome = TestStore.addTransaction(
            context: context,
            account: account,
            amount: TestCalendar.decimal("20.00"),
            merchant: "Bizum reembolso",
            date: june10,
            category: .income
        )
        excludedIncome.isExcludedFromStats = true

        #expect(normalExpense.isExcludedFromStats == false)
        #expect(excludedExpense.isExcludedFromStats == true)
        #expect(FinancialAnalytics.isCountable(excludedExpense) == false)
        #expect(excludedExpense.isExpense == false)
        #expect(excludedIncome.isIncome == false)
        #expect(FinancialAnalytics.isCountable(normalExpense))
        #expect(normalIncome.isIncome)

        let summary = FinancialAnalytics.monthSummary(
            transactions: [normalExpense, excludedExpense, normalIncome, excludedIncome],
            month: june10,
            calendar: TestCalendar.utc
        )
        #expect(summary.income == TestCalendar.decimal("100.00"))
        #expect(summary.expenses == TestCalendar.decimal("50.00"))

        let categories = FinancialAnalytics.spendingByCategory(
            transactions: [normalExpense, excludedExpense],
            month: june10,
            calendar: TestCalendar.utc
        )
        #expect(categories.count == 1)
        #expect(categories.first?.category == .groceries)
        #expect(categories.first?.amount == TestCalendar.decimal("50.00"))
    }

    // MARK: - 2. Comparativa mensual

    @Test("monthComparison calcula delta, porcentaje y top 3 categorías del mes actual")
    func monthComparisonComputesDeltaAndTopCategories() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta Corriente")

        let may = 2026
        let transactions = [
            // Mes anterior: 150 € de gasto
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-100.00"), merchant: "Súper", date: TestCalendar.date(may, 5, 10), category: .groceries),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-50.00"), merchant: "Restaurante", date: TestCalendar.date(may, 5, 12), category: .dining),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("2000.00"), merchant: "Nómina", date: TestCalendar.date(may, 5, 1), category: .income),
            // Mes actual: 140 € de gasto (más uno excluido que no debe contar)
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-60.00"), merchant: "Súper", date: TestCalendar.date(may, 6, 3), category: .groceries),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-40.00"), merchant: "Restaurante", date: TestCalendar.date(may, 6, 4), category: .dining),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-30.00"), merchant: "Metro", date: TestCalendar.date(may, 6, 5), category: .transport),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-10.00"), merchant: "Cine", date: TestCalendar.date(may, 6, 6), category: .leisure),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-500.00"), merchant: "Viaje reembolsado", date: TestCalendar.date(may, 6, 7), category: .travel)
        ]
        transactions.last?.isExcludedFromStats = true

        let reference = TestCalendar.date(2026, 6, 15)
        let comparison = FinancialAnalytics.monthComparison(
            transactions: transactions,
            month: reference,
            calendar: TestCalendar.utc
        )

        #expect(comparison.current.income == .zero)
        #expect(comparison.current.expenses == TestCalendar.decimal("140.00"))
        #expect(comparison.previous.income == TestCalendar.decimal("2000.00"))
        #expect(comparison.previous.expenses == TestCalendar.decimal("150.00"))
        #expect(comparison.expenseDelta == TestCalendar.decimal("-10.00"))
        let percent = try #require(comparison.expenseDeltaPercent)
        #expect(abs(percent - (-10.0 / 150.0)) < 0.0001)
        #expect(comparison.topCategories.count == 3)
        #expect(comparison.topCategories.map(\.category) == [.groceries, .dining, .transport])
        #expect(comparison.topCategories.map(\.amount) == [
            TestCalendar.decimal("60.00"),
            TestCalendar.decimal("40.00"),
            TestCalendar.decimal("30.00")
        ])
    }

    @Test("monthComparison sin gasto el mes anterior deja el porcentaje en nil")
    func monthComparisonWithoutPreviousExpensesHasNilPercent() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let june = TestCalendar.date(2026, 6, 10)
        let transaction = TestStore.addTransaction(
            context: context,
            account: account,
            amount: TestCalendar.decimal("-45.00"),
            merchant: "Súper",
            date: june,
            category: .groceries
        )

        let comparison = FinancialAnalytics.monthComparison(
            transactions: [transaction],
            month: june,
            calendar: TestCalendar.utc
        )
        #expect(comparison.previous.expenses == .zero)
        #expect(comparison.expenseDelta == TestCalendar.decimal("45.00"))
        #expect(comparison.expenseDeltaPercent == nil)
        #expect(comparison.topCategories.count == 1)
    }

    // MARK: - 3. Notificaciones locales

    @Test("NotificationService construye peticiones deterministas sin permisos del sistema")
    func notificationRequestsAreBuiltWithoutPermissions() throws {
        let context = try TestStore.makeContext()
        let account = TestStore.addAccount(context: context, name: "Cuenta")
        let now = TestCalendar.date(2026, 6, 10, hour: 10)

        let connection = TestStore.addConnection(
            context: context,
            name: "BBVA",
            consentValidUntil: TestCalendar.date(2026, 6, 20, hour: 10)
        )

        let nearExpensiveBill = UpcomingBill(
            id: "iberdrola|monthly",
            merchantName: "Iberdrola",
            category: .utilities,
            estimatedAmount: TestCalendar.decimal("60.00"),
            expectedDate: TestCalendar.date(2026, 6, 15, hour: 10),
            cadence: .monthly,
            lastPaidDate: TestCalendar.date(2026, 5, 15, hour: 10),
            lastPaidAmount: TestCalendar.decimal("60.00"),
            accountName: "Cuenta",
            occurrences: 3
        )
        let cheapBill = UpcomingBill(
            id: "agua|monthly",
            merchantName: "Aguas",
            category: .utilities,
            estimatedAmount: TestCalendar.decimal("10.00"),
            expectedDate: TestCalendar.date(2026, 6, 15, hour: 10),
            cadence: .monthly,
            lastPaidDate: TestCalendar.date(2026, 5, 15, hour: 10),
            lastPaidAmount: TestCalendar.decimal("10.00"),
            accountName: "Cuenta",
            occurrences: 3
        )
        let farBill = UpcomingBill(
            id: "alquiler|monthly",
            merchantName: "Alquiler",
            category: .housing,
            estimatedAmount: TestCalendar.decimal("800.00"),
            expectedDate: TestCalendar.date(2026, 6, 25, hour: 10),
            cadence: .monthly,
            lastPaidDate: TestCalendar.date(2026, 5, 25, hour: 10),
            lastPaidAmount: TestCalendar.decimal("800.00"),
            accountName: "Cuenta",
            occurrences: 3
        )

        let netflix = SubscriptionItem(
            key: "netflix",
            merchantName: "Netflix",
            category: .subscriptions,
            amount: TestCalendar.decimal("17.99"),
            cadence: .monthly,
            nextChargeDate: TestCalendar.date(2026, 6, 14, hour: 10),
            lastChargeDate: TestCalendar.date(2026, 5, 14, hour: 10),
            monthlyEquivalent: TestCalendar.decimal("17.99"),
            annualCost: TestCalendar.decimal("215.88")
        )
        let cheapSubscription = SubscriptionItem(
            key: "icloud",
            merchantName: "iCloud+",
            category: .subscriptions,
            amount: TestCalendar.decimal("0.99"),
            cadence: .monthly,
            nextChargeDate: TestCalendar.date(2026, 6, 14, hour: 10),
            lastChargeDate: TestCalendar.date(2026, 5, 14, hour: 10),
            monthlyEquivalent: TestCalendar.decimal("0.99"),
            annualCost: TestCalendar.decimal("11.88")
        )
        let dismissedSubscription = SubscriptionItem(
            key: "dismissed",
            merchantName: "Descartada",
            category: .subscriptions,
            amount: TestCalendar.decimal("25.00"),
            cadence: .monthly,
            nextChargeDate: TestCalendar.date(2026, 6, 14, hour: 10),
            lastChargeDate: TestCalendar.date(2026, 5, 14, hour: 10),
            monthlyEquivalent: TestCalendar.decimal("25.00"),
            annualCost: TestCalendar.decimal("300.00"),
            isDismissed: true
        )

        let groceriesBudget = Budget(category: .groceries, monthlyLimit: TestCalendar.decimal("100.00"))
        let transportBudget = Budget(category: .transport, monthlyLimit: TestCalendar.decimal("100.00"))
        let leisureBudget = Budget(category: .leisure, monthlyLimit: TestCalendar.decimal("100.00"))

        let excludedGroceries = TestStore.addTransaction(
            context: context,
            account: account,
            amount: TestCalendar.decimal("-1000.00"),
            merchant: "Compra excluida",
            date: TestCalendar.date(2026, 6, 5),
            category: .groceries
        )
        excludedGroceries.isExcludedFromStats = true
        let transactions = [
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-85.00"), merchant: "Mercadona", date: TestCalendar.date(2026, 6, 5), category: .groceries),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-120.00"), merchant: "Renfe", date: TestCalendar.date(2026, 6, 5), category: .transport),
            TestStore.addTransaction(context: context, account: account, amount: TestCalendar.decimal("-10.00"), merchant: "Cine", date: TestCalendar.date(2026, 6, 5), category: .leisure),
            excludedGroceries
        ]

        let requests = NotificationService.makeRequests(
            connections: [connection],
            upcomingBills: [nearExpensiveBill, cheapBill, farBill],
            subscriptions: [netflix, cheapSubscription, dismissedSubscription],
            budgets: [groceriesBudget, transportBudget, leisureBudget],
            transactions: transactions,
            now: now,
            calendar: TestCalendar.utc
        )

        #expect(requests.count == 5)
        #expect(requests.allSatisfy { $0.identifier.hasPrefix(NotificationService.identifierPrefix) })

        // Consentimiento: 7 días antes de caducar (20 jun -> 13 jun)
        let consentRequest = try #require(requests.first { $0.identifier.hasPrefix("libretadigital.alert.consent.") })
        let consentTrigger = try #require(consentRequest.trigger as? UNCalendarNotificationTrigger)
        let consentFire = try #require(TestCalendar.utc.date(from: consentTrigger.dateComponents))
        #expect(consentFire == TestCalendar.date(2026, 6, 13, hour: 10))
        #expect(consentRequest.content.title.contains("Consentimiento"))

        // Recibo >= 15 € dentro de 2–7 días: aviso 48 h antes (15 jun -> 13 jun)
        let billRequest = try #require(requests.first { $0.identifier == "libretadigital.alert.bill.iberdrola_monthly" })
        let billTrigger = try #require(billRequest.trigger as? UNCalendarNotificationTrigger)
        let billFire = try #require(TestCalendar.utc.date(from: billTrigger.dateComponents))
        #expect(billFire == TestCalendar.date(2026, 6, 13, hour: 10))
        #expect(billRequest.content.title == "Próximo cobro importante")
        #expect(requests.contains { $0.identifier.contains("agua") } == false)
        #expect(requests.contains { $0.identifier.contains("alquiler") } == false)

        // Suscripción >= 15 € dentro de 2–7 días: aviso 48 h antes (14 jun -> 12 jun)
        let subscriptionRequest = try #require(requests.first { $0.identifier == "libretadigital.alert.subscription.netflix" })
        let subscriptionTrigger = try #require(subscriptionRequest.trigger as? UNCalendarNotificationTrigger)
        let subscriptionFire = try #require(TestCalendar.utc.date(from: subscriptionTrigger.dateComponents))
        #expect(subscriptionFire == TestCalendar.date(2026, 6, 12, hour: 10))
        #expect(requests.contains { $0.identifier.contains("icloud") } == false)
        #expect(requests.contains { $0.identifier.contains("dismissed") } == false)

        // Presupuestos: 85 % -> aviso 80 %; 120 % -> superado; 10 % -> sin aviso
        let warningRequest = try #require(requests.first { $0.identifier == "libretadigital.alert.budget.groceries.warning" })
        #expect(warningRequest.content.title.contains("80"))
        let exceededRequest = try #require(requests.first { $0.identifier == "libretadigital.alert.budget.transport.exceeded" })
        #expect(exceededRequest.content.title.contains("superado"))
        #expect(requests.contains { $0.identifier.contains("budget.leisure") } == false)
        let budgetTrigger = try #require(warningRequest.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(budgetTrigger.timeInterval == 5)
    }

    @Test("rescheduleNotifications con enabled=false limpia las alertas pendientes")
    func disabledNotificationsClearPendingAlerts() async throws {
        let suiteName = "libretadigital.tests.notifications.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = NotificationService(defaults: defaults)

        await service.rescheduleNotifications(
            connections: [],
            upcomingBills: [],
            subscriptions: [],
            budgets: [],
            transactions: [],
            enabled: false,
            now: TestCalendar.date(2026, 6, 10),
            calendar: TestCalendar.utc
        )
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        let managed = pending.filter { $0.identifier.hasPrefix(NotificationService.identifierPrefix) }
        #expect(managed.isEmpty)
        #expect(defaults.object(forKey: NotificationService.budgetStateDefaultsKey) == nil)
    }

    // MARK: - 4. Backup automático

    @Test("BackupService exporta libretadigital-autobackup.json como máximo una vez cada 24 h")
    func autoBackupRespectsDailyIntervalAndWritesFile() throws {
        let suiteName = "libretadigital.tests.backup.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = BackupService(defaults: defaults)
        let context = try TestStore.makeContext()
        context.insert(Budget(category: .groceries, monthlyLimit: TestCalendar.decimal("300.00")))
        try context.save()

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hucha-backup-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let now = TestCalendar.date(2026, 6, 10, hour: 10)
        let firstURL = try #require(
            try service.performAutoBackupIfNeeded(context: context, now: now, directoryOverride: directory)
        )
        #expect(firstURL.lastPathComponent == BackupService.autoBackupFileName)
        #expect(firstURL.lastPathComponent == "libretadigital-autobackup.json")
        #expect(FileManager.default.fileExists(atPath: firstURL.path))
        #expect(service.lastAutoBackupDate == now)

        let data = try Data(contentsOf: firstURL)
        let payload = try service.decode(data)
        #expect(payload.budgets.count == 1)
        #expect(payload.budgets.first?.category == "groceries")
        #expect(payload.budgets.first?.monthlyLimit == TestCalendar.decimal("300.00"))

        // Antes de 24 h no se vuelve a exportar
        let tooSoon = try service.performAutoBackupIfNeeded(
            context: context,
            now: now.addingTimeInterval(60 * 60),
            directoryOverride: directory
        )
        #expect(tooSoon == nil)
        #expect(service.lastAutoBackupDate == now)

        // Forzado sí exporta
        let forced = try #require(
            try service.performAutoBackupIfNeeded(
                context: context,
                now: now.addingTimeInterval(60 * 60),
                force: true,
                directoryOverride: directory
            )
        )
        #expect(forced == firstURL)

        // Pasadas 25 h se exporta de nuevo
        let nextDay = now.addingTimeInterval(25 * 60 * 60)
        let secondURL = try #require(
            try service.performAutoBackupIfNeeded(context: context, now: nextDay, directoryOverride: directory)
        )
        #expect(secondURL == firstURL)
        #expect(service.lastAutoBackupDate == nextDay)
    }

    @Test("BackupService usa Documentos/Backups como fallback si no hay iCloud Drive")
    func autoBackupFallsBackToDocumentsBackups() throws {
        let suiteName = "libretadigital.tests.backup.fallback.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = BackupService(defaults: defaults)
        let context = try TestStore.makeContext()
        context.insert(Budget(category: .dining, monthlyLimit: TestCalendar.decimal("120.00")))
        try context.save()

        let url = try #require(
            try service.performAutoBackupIfNeeded(
                context: context,
                now: TestCalendar.date(2026, 6, 10),
                force: true
            )
        )
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(url.lastPathComponent == "libretadigital-autobackup.json")
        if FileManager.default.url(forUbiquityContainerIdentifier: nil) == nil {
            #expect(url.deletingLastPathComponent().lastPathComponent == "Backups")
            let documents = try FileManager.default.url(
                for: .documentDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: false
            )
            #expect(url.deletingLastPathComponent().lastPathComponent == "Backups")
            #expect(url.path.hasPrefix(documents.path))
        }
    }
}
