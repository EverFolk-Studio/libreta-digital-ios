import SwiftUI

// MARK: - Icono de categoría

struct CategoryBadge: View {
    let category: TransactionCategory
    var isTransfer: Bool = false
    var size: CGFloat = 38

    private var tint: Color {
        isTransfer ? .secondary : CategoryPalette.color(for: category)
    }

    private var symbol: String {
        isTransfer ? "arrow.left.arrow.right" : category.systemImage
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.16))
            Image(systemName: symbol)
                .font(.system(size: size * 0.40, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Fila de movimiento

struct TransactionRow: View {
    let transaction: Transaction
    var isDiscreet: Bool = false
    var showsContext: Bool = true

    private var amountText: String {
        HuchaFormat.currency(transaction.amount, currencyCode: transaction.currencyCode, showSign: true, masked: isDiscreet)
    }

    private var amountColor: Color {
        if transaction.isInternalTransfer { return .secondary }
        return transaction.amount > 0 ? .huchaIncome : .primary
    }

    private var subtitle: String {
        var parts: [String] = [transaction.category.displayName]
        if let account = transaction.account {
            let bank = account.connection?.aspspName
            if let bank, !bank.isEmpty {
                parts.append("\(bank) · \(account.displayName)")
            } else {
                parts.append(account.displayName)
            }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: HuchaGrid.sm) {
            if let brand = BrandLogoCatalog.brand(for: transaction) {
                BrandLogoView(brand: brand, size: 38)
            } else {
                CategoryBadge(category: transaction.category, isTransfer: transaction.isInternalTransfer)
            }

            VStack(alignment: .leading, spacing: HuchaGrid.micro) {
                Text(transaction.displayTitle)
                    .font(HuchaType.body(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if showsContext {
                    Text(subtitle)
                        .font(HuchaType.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if !transaction.concept.isEmpty, transaction.concept != transaction.displayTitle {
                    Text(transaction.concept)
                        .font(HuchaType.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if transaction.isInternalTransfer {
                    Label("Traspaso interno", systemImage: "arrow.left.arrow.right")
                        .font(HuchaType.caption(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, HuchaGrid.xs)
                        .padding(.vertical, HuchaGrid.micro)
                        .background(Capsule().fill(Color.secondary.opacity(0.12)))
                }
                if transaction.isExcludedFromStats {
                    Label("Excluido", systemImage: "eye.slash")
                        .font(HuchaType.caption(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, HuchaGrid.xs)
                        .padding(.vertical, HuchaGrid.micro)
                        .background(Capsule().fill(Color.secondary.opacity(0.12)))
                        .accessibilityLabel("Excluido de estadísticas")
                }
            }

            Spacer(minLength: HuchaGrid.xs)

            VStack(alignment: .trailing, spacing: HuchaGrid.micro) {
                Text(amountText)
                    .font(HuchaType.body(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(amountColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(HuchaFormat.dayMonth(transaction.bookingDate))
                    .font(HuchaType.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, HuchaGrid.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Estado vacío

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: HuchaGrid.sm) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.huchaAccent)
                .frame(width: 64, height: 64)
                .background(Circle().fill(Color.huchaAccent.opacity(0.12)))
            Text(title)
                .font(HuchaType.title)
                .multilineTextAlignment(.center)
            Text(message)
                .font(HuchaType.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, HuchaGrid.xs)
    }
}

// MARK: - Estado del consentimiento PSD2

struct ConsentBadge: View {
    let status: ConsentStatus

    private var tint: Color {
        switch status {
        case .active: return .huchaIncome
        case .expiringSoon: return .huchaWarning
        case .expired: return .huchaExpense
        }
    }

    private var symbol: String {
        switch status {
        case .active: return "checkmark.shield.fill"
        case .expiringSoon: return "clock.badge.exclamationmark.fill"
        case .expired: return "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        Label(status.badgeText, systemImage: symbol)
            .font(HuchaType.caption(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(tint)
            .padding(.horizontal, HuchaGrid.xs)
            .padding(.vertical, HuchaGrid.micro)
            .background(Capsule().fill(tint.opacity(0.16)))
            .accessibilityLabel("Consentimiento: \(status.badgeText)")
    }
}

// MARK: - Banner de mensajes

struct MessageBanner: View {
    enum Style {
        case error
        case info

        var tint: Color {
            switch self {
            case .error: return .huchaExpense
            case .info: return .huchaAccent
            }
        }

        var symbol: String {
            switch self {
            case .error: return "exclamationmark.triangle.fill"
            case .info: return "checkmark.circle.fill"
            }
        }
    }

    let text: String
    let style: Style

    var body: some View {
        HStack(alignment: .top, spacing: HuchaGrid.xs) {
            Image(systemName: style.symbol)
                .font(HuchaType.body(.semibold))
                .foregroundStyle(style.tint)
            Text(text)
                .font(HuchaType.body)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(HuchaGrid.sm)
        .background(
            RoundedRectangle(cornerRadius: HuchaGrid.cardRadius, style: .continuous)
                .fill(style.tint.opacity(0.12))
        )
    }
}

// MARK: - Cabecera de sección

struct SectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: HuchaGrid.micro) {
            Text(title)
                .font(HuchaType.title)
            if let subtitle {
                Text(subtitle)
                    .font(HuchaType.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
