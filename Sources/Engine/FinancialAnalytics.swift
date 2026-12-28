import Foundation

struct MonthSummary: Sendable, Equatable {
    let income: Decimal
    let expenses: Decimal

    var net: Decimal {
        income - expenses
    }

    var savingsRate: Double {
        guard income > 0 else { return 0 }
        return max(0, min(1, net.doubleValue / income.doubleValue))
    }

    static let zero = MonthSummary(income: .zero, expenses: .zero)
}

struct CategorySpend: Sendable, Equatable, Identifiable {
    let category: TransactionCategory
    let amount: Decimal

    var id: String { category.rawValue }
}

struct MonthlyTotal: Sendable, Equatable, Identifiable {
    let monthStart: Date
    let income: Decimal
    let expenses: Decimal

    var id: Date { monthStart }
    var net: Decimal { income - expenses }
}

/// Comparativa del mes actual frente al anterior.
/// `expenseDelta` es positivo si este mes se gasta más que el mes pasado.
/// `expenseDeltaPercent` es una fracción (0,12 = +12 %) o `nil` si el mes anterior no tuvo gasto.
struct MonthComparison: Sendable, Equatable {
    let current: MonthSummary
    let previous: MonthSummary
    let expenseDelta: Decimal
    let expenseDeltaPercent: Double?
    let topCategories: [CategorySpend]
}

/// Cálculos agregados de liquidez, ingresos, gastos y evolución mensual.
/// Excluye traspasos internos y movimientos de cuentas de préstamo para no duplicar.
@MainActor
enum FinancialAnalytics {

    /// Liquidez total disponible: cuentas corrientes, ahorro y efectivo (nunca deudas).
    static func liquidity(of accounts: [BankAccount]) -> Decimal {
        accounts.reduce(Decimal.zero) { $0 + $1.liquidityContribution }.roundedMoney()
    }

    /// Deuda total expuesta por cuentas PSD2 (LOAN/CARD).
    static func liabilities(of accounts: [BankAccount]) -> Decimal {
        accounts.reduce(Decimal.zero) { $0 + $1.liabilityAmount }.roundedMoney()
    }

    /// Un movimiento computa en ingresos/gastos si no es traspaso interno, no es cero
    /// y no pertenece a una cuenta de préstamo (cuya deuda se gestiona en el apartado Préstamos).
    static func isCountable(_ transaction: Transaction) -> Bool {
        guard !transaction.isExcludedFromStats else { return false }
        guard !transaction.isInternalTransfer, transaction.amount != 0 else { return false }
        if let account = transaction.account, account.kind == .loan {
            return false
        }
        return true
    }

    static func isInMonth(_ date: Date, month: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, equalTo: month, toGranularity: .month)
    }

    static func monthSummary(
        transactions: [Transaction],
        month: Date = .now,
        calendar: Calendar = .current
    ) -> MonthSummary {
        var income: Decimal = .zero
        var expenses: Decimal = .zero
        for transaction in transactions where isCountable(transaction) {
            guard isInMonth(transaction.bookingDate, month: month, calendar: calendar) else { continue }
            if transaction.amount > 0 {
                income += transaction.amount
            } else {
                expenses += transaction.amount.absoluteValue
            }
        }
        return MonthSummary(income: income.roundedMoney(), expenses: expenses.roundedMoney())
    }

    static func spendingTransactions(
        transactions: [Transaction],
        month: Date = .now,
        calendar: Calendar = .current
    ) -> [Transaction] {
        transactions.filter { transaction in
            guard isCountable(transaction), transaction.amount < 0 else { return false }
            return isInMonth(transaction.bookingDate, month: month, calendar: calendar)
        }
    }

    static func spendingByCategory(
        transactions: [Transaction],
        month: Date = .now,
        calendar: Calendar = .current
    ) -> [CategorySpend] {
        var totals: [TransactionCategory: Decimal] = [:]
        for transaction in spendingTransactions(transactions: transactions, month: month, calendar: calendar) {
            totals[transaction.category, default: .zero] += transaction.amount.absoluteValue
        }
        return totals
            .map { CategorySpend(category: $0.key, amount: $0.value.roundedMoney()) }
            .sorted { lhs, rhs in
                if lhs.amount != rhs.amount { return lhs.amount > rhs.amount }
                return lhs.category.displayName < rhs.category.displayName
            }
    }

    /// Totales de los últimos `months` meses (incluido el actual), en orden cronológico.
    static func monthlyTotals(
        transactions: [Transaction],
        months: Int = 6,
        endingAt referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [MonthlyTotal] {
        let count = max(1, months)
        let currentStart = monthStart(for: referenceDate, calendar: calendar)
        var result: [MonthlyTotal] = []
        for offset in stride(from: -(count - 1), through: 0, by: 1) {
            guard let month = calendar.date(byAdding: .month, value: offset, to: currentStart) else { continue }
            let summary = monthSummary(transactions: transactions, month: month, calendar: calendar)
            result.append(MonthlyTotal(monthStart: month, income: summary.income, expenses: summary.expenses))
        }
        return result
    }

    /// Comparativa del gasto del mes indicado frente al mes anterior, con las 3 categorías
    /// con mayor gasto del mes actual.
    static func monthComparison(
        transactions: [Transaction],
        month: Date = .now,
        calendar: Calendar = .current
    ) -> MonthComparison {
        let current = monthSummary(transactions: transactions, month: month, calendar: calendar)
        let previousMonth = calendar.date(byAdding: .month, value: -1, to: month) ?? month
        let previous = monthSummary(transactions: transactions, month: previousMonth, calendar: calendar)
        let delta = (current.expenses - previous.expenses).roundedMoney()
        let percent: Double?
        if previous.expenses > 0 {
            percent = delta.doubleValue / previous.expenses.doubleValue
        } else {
            percent = nil
        }
        let topCategories = Array(spendingByCategory(transactions: transactions, month: month, calendar: calendar).prefix(3))
        return MonthComparison(
            current: current,
            previous: previous,
            expenseDelta: delta,
            expenseDeltaPercent: percent,
            topCategories: topCategories
        )
    }

    static func monthStart(for date: Date, calendar: Calendar = .current) -> Date {
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: components) ?? date
    }
}
