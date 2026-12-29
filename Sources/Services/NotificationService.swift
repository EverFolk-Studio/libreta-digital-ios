import Foundation
import SwiftData
import UserNotifications

/// Notificaciones locales de Libreta Digital: caducidad de consentimientos PSD2,
/// cobros próximos importantes y presupuestos mensuales al 80 % / 100 %.
@MainActor
final class NotificationService {
    static let shared = NotificationService()

    static let identifierPrefix = "libretadigital.alert."
    static let consentLeadDays = 7
    static let highChargeMinimumAmount: Decimal = 15
    static let highChargeWindowDays = 2...7
    static let highChargeLeadHours = 48
    static let budgetWarningRatio = 0.8
    static let budgetExceededRatio = 1.0
    static let budgetStateDefaultsKey = "libretadigital.notifications.budgetStates"

    private let center: UNUserNotificationCenter
    private let defaults: UserDefaults

    init(center: UNUserNotificationCenter = .current(), defaults: UserDefaults = .standard) {
        self.center = center
        self.defaults = defaults
    }

    /// Solicita permiso para mostrar alertas locales. Devuelve si el usuario lo concede.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    // MARK: - Construcción de peticiones (sin depender de permisos)

    /// Construye las peticiones de notificación de forma determinista.
    /// No toca `UNUserNotificationCenter`, por lo que es seguro testearlo sin permisos.
    static func makeRequests(
        connections: [BankConnection],
        upcomingBills: [UpcomingBill],
        subscriptions: [SubscriptionItem],
        budgets: [Budget],
        transactions: [Transaction],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [UNNotificationRequest] {
        var requests: [UNNotificationRequest] = []
        let today = calendar.startOfDay(for: now)

        // 1. Consentimientos bancarios: aviso 7 días antes de caducar.
        for connection in connections where !connection.isRevoked {
            guard connection.consentValidUntil > now else { continue }
            guard let leadDate = calendar.date(byAdding: .day, value: -consentLeadDays, to: connection.consentValidUntil),
                  leadDate > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Consentimiento bancario a punto de caducar"
            content.body = "\(connection.aspspName) caduca el \(HuchaFormat.dayMonthYear(connection.consentValidUntil)). Renueva el acceso en Ajustes para seguir sincronizando."
            content.sound = .default
            let identifier = identifierPrefix + "consent." + stableComponent(connection.id.uuidString)
            requests.append(
                UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: calendarTrigger(for: leadDate, calendar: calendar)
                )
            )
        }

        // 2. Cobros próximos importantes (recibos y suscripciones >= 15 € en 2–7 días), aviso 48 h antes.
        for bill in upcomingBills where bill.estimatedAmount >= highChargeMinimumAmount {
            let chargeDay = calendar.startOfDay(for: bill.expectedDate)
            let days = calendar.dateComponents([.day], from: today, to: chargeDay).day ?? 0
            guard highChargeWindowDays.contains(days) else { continue }
            guard let fireDate = calendar.date(byAdding: .hour, value: -highChargeLeadHours, to: bill.expectedDate),
                  fireDate > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Próximo cobro importante"
            content.body = "\(bill.merchantName): \(HuchaFormat.currency(bill.estimatedAmount)) previsto el \(HuchaFormat.dayMonthYear(bill.expectedDate))."
            content.sound = .default
            let identifier = identifierPrefix + "bill." + stableComponent(bill.id)
            requests.append(
                UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: calendarTrigger(for: fireDate, calendar: calendar)
                )
            )
        }

        for item in subscriptions where !item.isDismissed && item.amount >= highChargeMinimumAmount {
            let chargeDay = calendar.startOfDay(for: item.nextChargeDate)
            let days = calendar.dateComponents([.day], from: today, to: chargeDay).day ?? 0
            guard highChargeWindowDays.contains(days) else { continue }
            guard let fireDate = calendar.date(byAdding: .hour, value: -highChargeLeadHours, to: item.nextChargeDate),
                  fireDate > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Próximo cobro importante"
            content.body = "\(item.merchantName): \(HuchaFormat.currency(item.amount)) el \(HuchaFormat.dayMonthYear(item.nextChargeDate))."
            content.sound = .default
            let identifier = identifierPrefix + "subscription." + stableComponent(item.key)
            requests.append(
                UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: calendarTrigger(for: fireDate, calendar: calendar)
                )
            )
        }

        // 3. Presupuestos mensuales: aviso al superar el 80 % o el 100 % del límite.
        let spending = Dictionary(
            uniqueKeysWithValues: FinancialAnalytics.spendingByCategory(
                transactions: transactions,
                month: now,
                calendar: calendar
            ).map { ($0.category, $0.amount) }
        )
        for budget in budgets where budget.monthlyLimit > 0 {
            let spent = spending[budget.category, default: .zero]
            let ratio = spent.doubleValue / budget.monthlyLimit.doubleValue
            let state: String
            let title: String
            if ratio >= budgetExceededRatio {
                state = "exceeded"
                title = "Presupuesto mensual superado"
            } else if ratio >= budgetWarningRatio {
                state = "warning"
                title = "Presupuesto mensual al 80 %"
            } else {
                continue
            }
            let percent = Int((ratio * 100).rounded())
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = "\(budget.category.displayName): \(HuchaFormat.currency(spent)) de \(HuchaFormat.currency(budget.monthlyLimit)) (\(percent) %)."
            content.sound = .default
            let identifier = identifierPrefix + "budget." + stableComponent(budget.categoryRaw) + "." + state
            requests.append(
                UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
                )
            )
        }

        return requests.sorted { $0.identifier < $1.identifier }
    }

    // MARK: - Reprogramación

    /// Limpia las alertas previas (`libretadigital.alert.*`) y, si `enabled` es true,
    /// programa las peticiones actuales de forma determinista.
    func rescheduleNotifications(
        connections: [BankConnection],
        upcomingBills: [UpcomingBill],
        subscriptions: [SubscriptionItem],
        budgets: [Budget],
        transactions: [Transaction],
        enabled: Bool,
        now: Date = .now,
        calendar: Calendar = .current
    ) async {
        let pending = await center.pendingNotificationRequests()
        let managedIDs = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(Self.identifierPrefix) }

        guard enabled else {
            if !managedIDs.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: managedIDs)
            }
            defaults.removeObject(forKey: Self.budgetStateDefaultsKey)
            return
        }

        let allRequests = Self.makeRequests(
            connections: connections,
            upcomingBills: upcomingBills,
            subscriptions: subscriptions,
            budgets: budgets,
            transactions: transactions,
            now: now,
            calendar: calendar
        )

        let monthKey = Self.monthKey(for: now, calendar: calendar)
        var notifiedStates = (defaults.dictionary(forKey: Self.budgetStateDefaultsKey) as? [String: Bool]) ?? [:]
        notifiedStates = notifiedStates.filter { $0.key.hasPrefix(monthKey + "|") }

        var requestsToAdd: [UNNotificationRequest] = []
        var keptIDs: Set<String> = []
        for request in allRequests {
            if request.identifier.contains(".budget.") {
                let stateKey = "\(monthKey)|\(request.identifier)"
                if notifiedStates[stateKey] == true {
                    if managedIDs.contains(request.identifier) {
                        keptIDs.insert(request.identifier)
                    }
                    continue
                }
                notifiedStates[stateKey] = true
            }
            requestsToAdd.append(request)
        }

        let newIDs = Set(requestsToAdd.map(\.identifier))
        let staleIDs = managedIDs.filter { !newIDs.contains($0) && !keptIDs.contains($0) }
        if !staleIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: staleIDs)
        }

        for request in requestsToAdd {
            try? await center.add(request)
        }
        defaults.set(notifiedStates, forKey: Self.budgetStateDefaultsKey)
    }

    /// Recoge los datos de SwiftData, calcula los recibos previstos y reprograma alertas.
    func rescheduleFromContext(
        context: ModelContext,
        enabled: Bool,
        now: Date = .now,
        calendar: Calendar = .current
    ) async {
        let connections = (try? context.fetch(FetchDescriptor<BankConnection>())) ?? []
        let subscriptions = (try? context.fetch(FetchDescriptor<SubscriptionItem>())) ?? []
        let budgets = (try? context.fetch(FetchDescriptor<Budget>())) ?? []
        let transactions = (try? context.fetch(FetchDescriptor<Transaction>())) ?? []
        let upcomingBills = BillForecastEngine.detect(
            from: transactions,
            referenceDate: now,
            calendar: calendar
        )
        await rescheduleNotifications(
            connections: connections,
            upcomingBills: upcomingBills,
            subscriptions: subscriptions,
            budgets: budgets,
            transactions: transactions,
            enabled: enabled,
            now: now,
            calendar: calendar
        )
    }

    // MARK: - Helpers

    private static func calendarTrigger(for date: Date, calendar: Calendar) -> UNCalendarNotificationTrigger {
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }

    private static func stableComponent(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let mapped = raw.unicodeScalars.map { scalar -> String in
            allowed.contains(scalar) ? String(scalar) : "_"
        }.joined()
        let lowered = mapped.lowercased()
        return lowered.isEmpty ? "item" : lowered
    }

    private static func monthKey(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", components.year ?? 0, components.month ?? 0)
    }
}
