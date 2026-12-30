import SwiftUI

/// Bienvenida a pantalla completa con imagen contextual, retícula de 8 pt y acciones de conexión o demo.
struct WelcomeHeroView: View {
    var onConnectBank: () -> Void
    var onTryDemo: () -> Void
    var onExplore: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image("WelcomeHero")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.0), location: 0.35),
                    .init(color: .black.opacity(0.55), location: 0.62),
                    .init(color: .black.opacity(0.92), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: HuchaGrid.sm) {
                Text("Libreta Digital · 100 % local")
                    .font(HuchaType.caption(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, HuchaGrid.sm)
                    .padding(.vertical, HuchaGrid.xs)
                    .huchaGlassInset(cornerRadius: 999)
                    .padding(.top, HuchaGrid.lg)

                Spacer(minLength: HuchaGrid.lg)

                VStack(alignment: .leading, spacing: HuchaGrid.sm) {
                    Text("Tu banca española, clara y privada")
                        .font(HuchaType.hero)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Todas tus cuentas, suscripciones, recibos y préstamos en un solo lugar, sin salir de tu iPhone.")
                        .font(HuchaType.body(.regular))
                        .foregroundStyle(.white.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: onConnectBank) {
                        Label("Conectar mi banco", systemImage: "building.columns.fill")
                            .font(HuchaType.body(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, HuchaGrid.xs)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.huchaAccent)
                    .controlSize(.large)

                    Button(action: onTryDemo) {
                        Label("Probar con datos demo", systemImage: "sparkles")
                            .font(HuchaType.body(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, HuchaGrid.xs)
                            .huchaGlassInset(cornerRadius: HuchaGrid.sm)
                    }
                    .buttonStyle(.plain)
                    .controlSize(.large)

                    Button(action: onExplore) {
                        Text("Explorar sin conectar")
                            .font(HuchaType.caption(.medium))
                            .foregroundStyle(.white.opacity(0.78))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, HuchaGrid.micro)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, HuchaGrid.md)
            }
            .padding(.horizontal, HuchaGrid.md)
            .frame(maxWidth: 520, maxHeight: .infinity, alignment: .leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .background(Color.black)
    }
}
