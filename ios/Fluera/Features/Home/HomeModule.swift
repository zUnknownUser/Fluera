import SwiftUI

enum HomeModule: CaseIterable, Hashable {
    case conversation, stories, widgets, professions, friend, social

    var title: String {
        switch self {
        case .conversation: "Conversação"
        case .stories: "Histórias"
        case .widgets: "Widgets"
        case .professions: "Profissões"
        case .friend: "Amigo virtual"
        case .social: "Mundo social"
        }
    }

    var artwork: ImageResource {
        switch self {
        case .conversation: .homeConversation
        case .stories: .homeStories
        case .widgets: .homeWidgets
        case .professions: .homeProfessions
        case .friend: .homeFriend
        case .social: .homeSocial
        }
    }

    var availability: String {
        self == .social ? "Prévia local" : "Em breve"
    }

    var summary: String {
        switch self {
        case .conversation:
            "Pratique inglês no aeroporto com Maya, por voz ou por texto."
        case .stories:
            "Entre em uma história em inglês. Suas respostas e escolhas decidem o que acontece a seguir."
        case .widgets:
            "Faça exercícios rápidos de inglês direto na tela de início do iPhone."
        case .professions:
            "Treine o inglês da sua profissão com situações de trabalho em áreas como tecnologia, saúde e música."
        case .social:
            "Explore uma praça 3D nesta prévia local."
        case .friend:
            "Troque mensagens e áudios com um amigo virtual que lembra das suas conversas e adapta o inglês ao seu nível."
        }
    }
}

struct ModulePreview: View {
    let module: HomeModule

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(module.artwork)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 28))
                    .frame(maxHeight: 340)
                    .accessibilityHidden(true)
                Text(module.title)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(module.summary)
                    .font(.body)
                    .foregroundStyle(.primary)
                Text("Em breve")
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.blue.opacity(0.1), in: Capsule())
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationBarTitleDisplayMode(.inline)
    }
}
