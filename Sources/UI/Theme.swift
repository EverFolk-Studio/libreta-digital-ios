import SwiftUI
import UIKit

// MARK: - Paleta semántica adaptativa

extension Color {
    /// Azul cobalto `#1D4ED8` (claro) / `#3B82F6` (oscuro).
    static let huchaAccent = Color(light: 0x1D4ED8, dark: 0x3B82F6)
    /// Ingreso / positivo `#16A34A` (claro) / `#22C55E` (oscuro).
    static let huchaIncome = Color(light: 0x16A34A, dark: 0x22C55E)
    /// Gasto / alerta `#DC2626` (claro) / `#EF4444` (oscuro).
    static let huchaExpense = Color(light: 0xDC2626, dark: 0xEF4444)
    /// Aviso / próximo cobro `#D97706` (claro) / `#F59E0B` (oscuro).
    static let huchaWarning = Color(light: 0xD97706, dark: 0xF59E0B)

    static let huchaBackground = Color(uiColor: .systemGroupedBackground)
    static let huchaSurface = Color(uiColor: .secondarySystemGroupedBackground)
    static let huchaTertiarySurface = Color(uiColor: .tertiarySystemGroupedBackground)

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        let red = CGFloat((hex >> 16) & 0xFF) / 255
        let green = CGFloat((hex >> 8) & 0xFF) / 255
        let blue = CGFloat(hex & 0xFF) / 255
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }
}

// MARK: - Retícula espacial de 8 pt

enum HuchaGrid {
    static let unit: CGFloat = 8
    static let micro: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 16
    static let md: CGFloat = 24
    static let lg: CGFloat = 32
    static let xl: CGFloat = 40
    static let cardRadius: CGFloat = 16
    static let heroRadius: CGFloat = 24
}

// MARK: - Escala tipográfica estricta de 4 niveles

enum HuchaType {
    /// Cifras protagonistas: liquidez total, coste mensual, deuda total y saldo Wallet.
    static let hero: Font = .system(size: 36, weight: .bold, design: .rounded)

    static func title(_ weight: Font.Weight = .bold) -> Font {
        .title3.weight(weight)
    }

    static let title: Font = .title3.weight(.bold)

    static func body(_ weight: Font.Weight = .regular) -> Font {
        .subheadline.weight(weight)
    }

    static let body: Font = .subheadline
    static let bodyMonospaced: Font = .subheadline.monospaced()

    static func caption(_ weight: Font.Weight = .regular) -> Font {
        .caption.weight(weight)
    }

    static let caption: Font = .caption
}

// MARK: - Fondo ambiental y superficies de vidrio

struct HuchaNightAmbientKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var huchaNightAmbient: Bool {
        get { self[HuchaNightAmbientKey.self] }
        set { self[HuchaNightAmbientKey.self] = newValue }
    }
}

struct HuchaBackdropModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.huchaNightAmbient) private var isNightAmbient

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    if isNightAmbient {
                        Color(hex: 0x050810)
                        GeometryReader { proxy in
                            let span = max(proxy.size.width, proxy.size.height)
                            // Resplandor lunar cobalto desde la esquina superior derecha.
                            RadialGradient(
                                colors: [
                                    Color(hex: 0x2563EB).opacity(0.24),
                                    .clear
                                ],
                                center: .topTrailing,
                                startRadius: 0,
                                endRadius: span * 0.85
                            )
                            // Rebote ambiental esmeralda suave en el centro-izquierda.
                            RadialGradient(
                                colors: [
                                    Color(hex: 0x10B981).opacity(0.14),
                                    .clear
                                ],
                                center: UnitPoint(x: 0, y: 0.55),
                                startRadius: 0,
                                endRadius: span * 0.75
                            )
                            // Relleno cálido de ángulo bajo.
                            RadialGradient(
                                colors: [
                                    Color(hex: 0xF59E0B).opacity(0.05),
                                    .clear
                                ],
                                center: .bottomLeading,
                                startRadius: 0,
                                endRadius: span * 0.9
                            )
                            // Viñeta suave para simular baja luminosidad nocturna.
                            RadialGradient(
                                colors: [
                                    .clear,
                                    Color.black.opacity(0.45)
                                ],
                                center: .center,
                                startRadius: span * 0.25,
                                endRadius: span * 0.75
                            )
                        }
                    } else {
                        Color.huchaBackground
                        GeometryReader { proxy in
                            let span = max(proxy.size.width, proxy.size.height)
                            RadialGradient(
                                colors: [
                                    Color.huchaAccent.opacity(colorScheme == .dark ? 0.16 : 0.08),
                                    .clear
                                ],
                                center: .topTrailing,
                                startRadius: 0,
                                endRadius: span * 0.95
                            )
                            RadialGradient(
                                colors: [
                                    Color.huchaIncome.opacity(colorScheme == .dark ? 0.10 : 0.05),
                                    .clear
                                ],
                                center: UnitPoint(x: 0, y: 0.55),
                                startRadius: 0,
                                endRadius: span * 0.85
                            )
                        }
                    }
                }
                .clipped()
                .ignoresSafeArea()
            }
    }
}

struct HuchaCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.huchaNightAmbient) private var isNightAmbient

    var padding: CGFloat
    var cornerRadius: CGFloat
    var elevated: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape
                    .fill(elevated ? AnyShapeStyle(.thinMaterial) : AnyShapeStyle(.ultraThinMaterial))
                    .overlay(
                        shape.fill(Color.huchaSurface.opacity(colorScheme == .dark ? 0.45 : 0.65))
                    )
            }
            .overlay {
                shape
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isNightAmbient ? 0.28 : (colorScheme == .dark ? 0.24 : 0.80)),
                                Color.white.opacity(isNightAmbient ? 0.04 : (colorScheme == .dark ? 0.05 : 0.20))
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
            }
            .shadow(
                color: Color.black.opacity(isNightAmbient ? 0.50 : (colorScheme == .dark ? 0.32 : 0.06)),
                radius: elevated ? 18 : 12,
                x: 0,
                y: elevated ? 8 : 5
            )
    }
}

struct HuchaGlassInsetModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.huchaNightAmbient) private var isNightAmbient

    var cornerRadius: CGFloat = HuchaGrid.xs

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(
                        shape.fill(Color.white.opacity(colorScheme == .dark ? 0.05 : 0.18))
                    )
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isNightAmbient ? 0.28 : (colorScheme == .dark ? 0.14 : 0.55)),
                            Color.white.opacity(isNightAmbient ? 0.04 : (colorScheme == .dark ? 0.14 : 0.55))
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.5
                )
            }
            .shadow(
                color: Color.black.opacity(isNightAmbient ? 0.50 : 0),
                radius: isNightAmbient ? 10 : 0,
                x: 0,
                y: isNightAmbient ? 4 : 0
            )
    }
}

extension View {
    /// Fondo agrupado con dos resplandores radiales ambientales para refractar el vidrio de las tarjetas.
    func huchaBackdrop() -> some View {
        modifier(HuchaBackdropModifier())
    }

    /// Tarjeta de vidrio esmerilado con material, velo de superficie, borde especular y sombra flotante.
    func huchaCard(
        padding: CGFloat = HuchaGrid.sm,
        cornerRadius: CGFloat = HuchaGrid.cardRadius,
        elevated: Bool = false
    ) -> some View {
        modifier(HuchaCardModifier(padding: padding, cornerRadius: cornerRadius, elevated: elevated))
    }

    /// Capa de vidrio translúcido anidada para métricas y chips dentro de una tarjeta.
    func huchaGlassInset(cornerRadius: CGFloat = HuchaGrid.xs) -> some View {
        modifier(HuchaGlassInsetModifier(cornerRadius: cornerRadius))
    }
}

// MARK: - Colores por categoría y por banco

enum CategoryPalette {
    static func color(for category: TransactionCategory) -> Color {
        switch category {
        case .groceries: return .green
        case .dining: return .orange
        case .transport: return .blue
        case .housing: return .indigo
        case .utilities: return .teal
        case .subscriptions: return .purple.opacity(0.85)
        case .health: return .red
        case .shopping: return .brown
        case .leisure: return .cyan
        case .education: return .mint
        case .travel: return .blue.opacity(0.8)
        case .insurance: return .teal.opacity(0.8)
        case .savings: return .green.opacity(0.8)
        case .income: return .huchaIncome
        case .transfers: return .secondary
        case .fees: return .brown.opacity(0.8)
        case .taxes: return .indigo.opacity(0.8)
        case .cash: return .green.opacity(0.7)
        case .debt: return .huchaExpense
        case .ai: return Color(hex: 0x0EA5E9)
        case .other: return .secondary
        }
    }
}

enum BankPalette {
    /// Color de marca para las tarjetas tipo Wallet. Tonos oscuros para garantizar contraste con texto blanco.
    static func color(for bankName: String) -> Color {
        guard let bank = BankLogoCatalog.bank(for: bankName) else {
            return Color(light: 0x1D4ED8, dark: 0x2563EB)
        }
        switch bank {
        case .bbva: return Color(light: 0x0B3A75, dark: 0x164E8C)
        case .caixaBank: return Color(light: 0x0E5666, dark: 0x116B7E)
        case .imagin: return Color(light: 0x00727C, dark: 0x008691)
        case .santander: return Color(light: 0xB31217, dark: 0xC81F24)
        case .openbank: return Color(light: 0xAD0060, dark: 0xC2006C)
        case .sabadell: return Color(light: 0x1F4E8C, dark: 0x2A63AC)
        case .ing: return Color(light: 0xB44A0B, dark: 0xC2570F)
        case .bankinter: return Color(light: 0xB4530A, dark: 0xC95F0C)
        case .abanca: return Color(light: 0x1D4E89, dark: 0x2868B3)
        case .cajamar: return Color(light: 0x0E6B33, dark: 0x128044)
        case .cajaRural: return Color(light: 0x0B6B32, dark: 0x0E8040)
        case .myInvestor: return Color(light: 0x1B2A6B, dark: 0x24388A)
        case .unicaja: return Color(light: 0x0B6B3E, dark: 0x0E8049)
        case .ibercaja: return Color(light: 0xB0161F, dark: 0xC4202A)
        case .kutxabank: return Color(light: 0x0F5E9C, dark: 0x1A77BD)
        case .evoBanco: return Color(light: 0x1B2550, dark: 0x26346A)
        case .revolut: return Color(light: 0x15171A, dark: 0x22262B)
        case .n26: return Color(light: 0x1F2D3A, dark: 0x2B3D4D)
        case .tradeRepublic: return Color(light: 0x0A0A0A, dark: 0x1A1A1A)
        case .wise: return Color(light: 0x163300, dark: 0x204A00)
        case .bunq: return Color(light: 0x3B22B8, dark: 0x4B30D6)
        }
    }
}
