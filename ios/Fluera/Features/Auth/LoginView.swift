import SwiftUI

struct LoginView: View {
    let isBusy: Bool
    let onApple: (() -> Void)?
    let onGoogle: (() -> Void)?
    let onEmail: (() -> Void)?
    init(isBusy: Bool = false, onApple: (() -> Void)? = nil, onGoogle: (() -> Void)? = nil, onEmail: (() -> Void)? = nil) { self.isBusy = isBusy; self.onApple = onApple; self.onGoogle = onGoogle; self.onEmail = onEmail }
    
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var showingNotice = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if size.width > size.height {
                HStack(spacing: 0) {
                    artwork
                        .frame(width: size.height * 0.8)
                        .ignoresSafeArea(edges: .leading)
                    ScrollView {
                        panel(compact: true)
                            .frame(minHeight: size.height)
                    }
                }
            } else {
                let height = min(size.width * 1.31, size.height * 0.65)
                ScrollView {
                    VStack(spacing: -32) {
                        artwork.frame(height: height)
                        panel(compact: size.height < 720)
                            .frame(minHeight: size.height - height + 32)
                            .background(.background, in: UnevenRoundedRectangle(
                                topLeadingRadius: 32, topTrailingRadius: 32
                            ))
                    }
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .ignoresSafeArea(edges: .top)
        .alert("Login ainda indisponível", isPresented: $showingNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Esta é uma prévia da tela de login. Nenhuma conta foi conectada.")
        }
    }

    private var artwork: some View {
        Color.clear
            .overlay {
                Image(.loginLondon)
                    .resizable()
                    .scaledToFill()
                    .accessibilityHidden(true)
            }
            .clipped()
            .overlay(alignment: .top) {
                Text("fluera")
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .tracking(-2)
                    .foregroundStyle(.white)
                    .accessibilityLabel("Fluera")
                    .padding(.top, verticalSizeClass == .compact ? 24 : 66)
            }
    }

    private func panel(compact: Bool) -> some View {
        let spacing: CGFloat = compact ? 24 : 36
        return VStack(spacing: spacing) {
            VStack(spacing: 10) {
                Text("Inglês para a vida real.")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(colorScheme == .dark ? Color.white : Color(red: 0.05, green: 0.12, blue: 0.23))
                    .accessibilityAddTraits(.isHeader)
                Text("Pratique conversas com IA e ganhe confiança para falar no dia a dia.")
                    .font(.body)
                    .foregroundStyle(Color(white: colorScheme == .dark ? 0.78 : 0.36))
                    .frame(maxWidth: 330)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            signInOptions
        }
        .padding(.horizontal, 24)
        .padding(.vertical, spacing)
        .frame(maxWidth: .infinity)
    }

    private var signInOptions: some View {
        VStack(spacing: 14) {
            Button {
                if let onApple { onApple() } else { showingNotice = true }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "apple.logo")
                        .font(.title2)
                        .accessibilityHidden(true)
                    Text("Continuar com a Apple")
                }
                .foregroundStyle(Color(.systemBackground))
            }
            .buttonStyle(LoginButtonStyle(fill: .primary))

            Button {
                if let onGoogle { onGoogle() } else { showingNotice = true }
            } label: {
                HStack(spacing: 12) {
                    Image(.googleMark)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 22, height: 22)
                        .accessibilityHidden(true)
                    Text("Continuar com o Google")
                }
                .foregroundStyle(Color(white: 0.12))
            }
            .buttonStyle(LoginButtonStyle(fill: .white, outline: Color(white: 0.46)))
            Button { if let onEmail { onEmail() } else { showingNotice = true } } label: {
                Label("Continuar com e-mail", systemImage: "envelope")
                    .foregroundStyle(.white)
            }
            .buttonStyle(LoginButtonStyle(fill: .blue))
        }
        .frame(maxWidth: 420)
        .disabled(isBusy)
    }
}

private struct LoginButtonStyle: ButtonStyle {
    let fill: Color
    var outline: Color = .clear

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28)
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(outline))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

#Preview {
    LoginView()
}
