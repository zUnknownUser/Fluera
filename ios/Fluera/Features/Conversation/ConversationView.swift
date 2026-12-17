import SwiftUI
import LearningCore

enum FlightStyle {
    static let blue = Color(red: 0.025, green: 0.33, blue: 0.80)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.46, green: 0.75, blue: 1, alpha: 1)
            : UIColor(red: 0.02, green: 0.31, blue: 0.75, alpha: 1)
    })
    static let ink = Color(red: 0.02, green: 0.08, blue: 0.20)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let background = Color(uiColor: .systemGroupedBackground)
}

struct FlightButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded, weight: .bold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(.white)
            .background(FlightStyle.blue, in: RoundedRectangle(cornerRadius: 18))
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}

struct ConversationView: View {
    @StateObject private var scene: ConversationScene

    init(access: ConversationAccess) {
        _scene = StateObject(wrappedValue: ConversationScene(access: access))
    }

    var body: some View {
        ConversationBriefing(practice: scene.presenter, interactor: scene.interactor)
    }
}

private struct ConversationBriefing: View {
    @ObservedObject var practice: ConversationPresenter
    let interactor: ConversationInteractor
    @State private var variant = ConversationVariant.standard
    @State private var showPractice = false
    @State private var showHistory = false
    @State private var confirmClear = false
    @State private var pendingSkill: ConversationSkill?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ticket
                startButtons
                if let error = practice.error { Text(error).font(.callout) }
            }
            .frame(maxWidth: 490)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .tint(FlightStyle.accent)
        .background(FlightStyle.background.ignoresSafeArea())
        .navigationTitle("Conversação")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if practice.canSave {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Meu progresso", systemImage: "chart.bar.fill") { showHistory = true }
                        .accessibilityIdentifier("flight.history")
                }
            }
        }
        .sheet(isPresented: $showHistory, onDismiss: {
            if let skill = pendingSkill {
                pendingSkill = nil
                start(.guided, focus: skill)
            }
        }) { history }
        .fullScreenCover(isPresented: $showPractice, onDismiss: interactor.close) {
            ConversationRoom(practice: practice, interactor: interactor)
        }
    }

    private var ticket: some View {
        VStack(spacing: 0) {
            Image(.heathrow)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
                .overlay {
                    LinearGradient(colors: [.clear, FlightStyle.ink.opacity(0.98)],
                                   startPoint: .center, endPoint: .bottom)
                }
                .overlay(alignment: .bottom) {
                    HStack(spacing: 10) {
                        Text("LHR")
                        Rectangle().frame(height: 1).opacity(0.5)
                        Image(systemName: "airplane").font(.headline)
                        Rectangle().frame(height: 1).opacity(0.5)
                        Text("EDI")
                    }
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(18)
                    .foregroundStyle(.white)
                    .accessibilityHidden(true)
                }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("B1").padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.blue.opacity(0.12), in: Capsule())
                    Label("3–5 min", systemImage: "clock")
                    Spacer(minLength: 0)
                    Text(variant == .standard ? "Viagem" : "Desafio")
                }
                .font(.subheadline.bold())
                .foregroundStyle(.tint)
                Text("Você perdeu seu voo")
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Text(variant == .standard
                     ? "Você está em Heathrow, em Londres. Remarque o voo para chegar a Edimburgo antes das 18h."
                     : "Em Heathrow, o voo direto está lotado. Encontre outra opção para chegar a Edimburgo antes das 18h.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            HStack(spacing: 8) {
                Circle().frame(width: 20).offset(x: -10)
                GeometryReader { proxy in
                    Path { path in
                        path.move(to: .zero)
                        path.addLine(to: CGPoint(x: proxy.size.width, y: 0))
                    }
                    .stroke(Color.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                }
                .frame(height: 1)
                Circle().frame(width: 20).offset(x: 10)
            }
            .foregroundStyle(FlightStyle.background)
            .accessibilityHidden(true)
            HStack(spacing: 12) {
                Image(.mayaAirport).resizable().frame(width: 52, height: 52)
                    .clipShape(Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Maya").font(.system(.headline, design: .rounded))
                    Text("Agente da companhia aérea").font(.subheadline)
                    Text("Voz gerada por IA").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 18)
        }
        .background(FlightStyle.surface)
        .clipShape(.rect(cornerRadius: 26))
        .shadow(color: FlightStyle.ink.opacity(0.07), radius: 10, y: 5)
    }

    private var startButtons: some View {
        VStack(spacing: 6) {
            Button {
                start(.live)
            } label: {
                Label("Conversar com Maya", systemImage: "waveform")
            }
            .buttonStyle(FlightButton())
            .disabled(!practice.liveAvailable)
            .opacity(practice.liveAvailable ? 1 : 0.52)
            .accessibilityIdentifier("flight.live")
            Button {
                start(.guided)
            } label: {
                Label("Prática guiada offline", systemImage: "text.bubble")
                    .font(.headline)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("flight.guided")
            Text(practice.liveAvailable
                 ? "A OpenAI recebe o diálogo. A ElevenLabs recebe o texto das novas falas de Maya para gerar a voz. Evite dados pessoais."
                 : "A conversa livre está indisponível. Na prática guiada, você escolhe entre frases prontas.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(variant == .standard ? "Experimentar o voo lotado" : "Voltar ao cenário original") {
                variant = variant == .standard ? .challenge : .standard
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
        }
    }

    private func start(_ mode: ConversationAttempt.Mode, focus: ConversationSkill? = nil) {
        interactor.begin(mode, variant: variant, focus: focus)
        showPractice = practice.stage == .talking
    }

    private var history: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ConversationSkill.allCases, id: \.self) { skill in
                        Button {
                            pendingSkill = skill
                            showHistory = false
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "play.circle.fill").font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(skill.title).font(.headline).foregroundStyle(.primary)
                                    Text(practice.levels[skill]?.label ?? "Ainda não praticou")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityHint("Treina esta habilidade com frases prontas.")
                        .accessibilityIdentifier("skill." + skill.rawValue)
                    }
                } header: {
                    Text("Você perdeu seu voo")
                } footer: {
                    Text("Toque em uma habilidade para treinar com frases prontas. O melhor resultado de cada uma fica neste aparelho, separado por conta.")
                }
                if !practice.levels.isEmpty {
                    Button("Apagar progresso", role: .destructive) { confirmClear = true }
                        .confirmationDialog("Apagar o progresso desta conversa?", isPresented: $confirmClear, titleVisibility: .visible) {
                            Button("Apagar", role: .destructive) { interactor.clearHistory() }
                        }
                }
            }
            .navigationTitle("Meu progresso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fechar") { showHistory = false }
                }
            }
        }
        .presentationBackground(FlightStyle.background)
        .tint(FlightStyle.accent)
        .presentationDetents([.medium, .large])
    }
}
