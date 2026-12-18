import SwiftUI

struct HomeView: View {
    @StateObject private var scene: ProfileScene
    let onSignOut: () -> Void
    let conversation: ConversationAccess

    init(
        service: (any ProfileServicing)?, accountDeletion: (any AccountDeleting)?,
        conversation: ConversationAccess = .init(), onSignOut: @escaping () -> Void
    ) {
        self.conversation = conversation
        _scene = StateObject(wrappedValue: ProfileScene(service: service, accountDeletion: accountDeletion))
        self.onSignOut = onSignOut
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: -30) {
                        HomeHeader(
                            profile: scene.presenter, interactor: scene.interactor,
                            onSignOut: onSignOut, topInset: proxy.safeAreaInsets.top, width: proxy.size.width
                        )
                        VStack(spacing: 0) {
                            NextStepView(profile: scene.presenter, interactor: scene.interactor, onSignOut: onSignOut)
                            ModuleCarousel(availableSize: proxy.size)
                        }
                            .frame(maxWidth: 620)
                            .frame(maxWidth: .infinity)
                            .background(.background, in: UnevenRoundedRectangle(
                                topLeadingRadius: 30, topTrailingRadius: 30
                            ))
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .ignoresSafeArea(edges: .top)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeModule.self) { module in
                if module == .conversation {
                    ConversationView(access: conversation)
                } else if module == .social {
                    SocialWorldView()
                } else {
                    ModulePreview(module: module)
                }
            }
        }
        .task { await scene.interactor.load() }
        .overlay(alignment: .bottom) { GlassToasts(events: scene.presenter.notices) }
    }
}

private struct HomeHeader: View {
    @ObservedObject var profile: ProfilePresenter
    let interactor: ProfileInteractor
    let onSignOut: () -> Void
    let topInset: CGFloat
    let width: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    private var firstName: String? {
        profile.displayName.split(whereSeparator: \.isWhitespace).first.map(String.init)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("fluera")
                .font(.system(size: 32, weight: .black, design: .rounded))
                .tracking(-1.4)
                .accessibilityLabel("Fluera")
            NavigationLink {
                ProfileView(model: profile, interactor: interactor, onSignOut: onSignOut)
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(.white)
                        .frame(width: 52, height: 52)
                        .overlay {
                            if let firstName {
                                Text(firstName.prefix(1).uppercased())
                                    .font(.system(size: 25, weight: .bold, design: .rounded))
                            } else {
                                Image(systemName: "person.fill").font(.title2)
                            }
                        }
                        .foregroundStyle(Color(red: 0.02, green: 0.38, blue: 0.87))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(firstName.map { "Olá, \($0)!" } ?? "Olá!")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 5) {
                            Text("Meu perfil").font(.subheadline.weight(.medium))
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(firstName == nil ? "Meu perfil" : "Meu perfil, \(profile.displayName)")
        }
        .foregroundStyle(.white)
        .padding(.leading, 24)
        .padding(.trailing, typeSize.isAccessibilitySize ? 24 : min(width, 620) * 0.44)
        .padding(.top, topInset + 6)
        .padding(.bottom, 58)
        .frame(maxWidth: 620, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            if !typeSize.isAccessibilitySize {
                Image(.homeSky)
                    .resizable()
                    .scaledToFill()
                    .frame(height: min(width / 2.1, 200))
                    .clipped()
                    .mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.2)))
                    .accessibilityHidden(true)
            }
        }
        .background(Color(red: 0.01, green: 0.38, blue: 0.92))
        .clipped()
    }
}

enum HomeNextStep: Equatable {
    case loading, profileUnavailable, createProfile, startConversation

    static func resolve(loaded: Bool, hasProfile: Bool, hasError: Bool) -> Self {
        guard loaded else { return hasError ? .profileUnavailable : .loading }
        return hasProfile ? .startConversation : .createProfile
    }
}

private struct NextStepView: View {
    @ObservedObject var profile: ProfilePresenter
    let interactor: ProfileInteractor
    let onSignOut: () -> Void

    private var step: HomeNextStep {
        .resolve(loaded: profile.loaded, hasProfile: profile.hasProfile, hasError: profile.error != nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pr\u{00f3}ximo passo")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            switch step {
            case .loading:
                ProgressView("Carregando perfil")
            case .profileUnavailable:
                Text("N\u{00e3}o foi poss\u{00ed}vel carregar seu perfil.")
                    .font(.body)
                Button {
                    Task { await interactor.load() }
                } label: {
                    actionLabel("Tentar novamente", icon: "arrow.clockwise")
                }
            case .createProfile:
                Text("Crie seu perfil").font(.title2.bold())
                Text("Personalize sua experi\u{00ea}ncia criando um perfil.").font(.body)
                NavigationLink {
                    ProfileView(model: profile, interactor: interactor, onSignOut: onSignOut)
                } label: {
                    actionLabel("Criar perfil", icon: "person.crop.circle.badge.plus")
                }
            case .startConversation:
                Text("Você perdeu seu voo").font(.title2.bold())
                Text("Converse em inglês com Maya e chegue a Edimburgo antes das 18h.").font(.body)
                NavigationLink(value: HomeModule.conversation) {
                    actionLabel("Praticar conversação", icon: "arrow.right")
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .foregroundStyle(.white)
            .background(Color(red: 0.02, green: 0.25, blue: 0.65), in: RoundedRectangle(cornerRadius: 14))
    }
}
