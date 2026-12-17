import SwiftUI
import LearningCore

struct ConversationSummary: View {
    @ObservedObject var practice: ConversationPresenter
    @ObservedObject var voice: ConversationVoice
    let replay: () -> Void
    let anotherFlight: () -> Void

    private var session: ConversationSession { practice.attempt.session }

    private var title: String {
        if practice.attempt.focus != nil { return "Trecho praticado" }
        if session.completed { return "Voo remarcado!" }
        return "Sua conversa com Maya"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                if session.isFinished || practice.attempt.focus != nil {
                    HStack(alignment: .top, spacing: 10) {
                        Image(.mayaAirport).resizable().frame(width: 44, height: 44)
                            .clipShape(Circle()).accessibilityHidden(true)
                        Text(session.maya)
                            .font(.system(.body, design: .rounded, weight: .medium))
                        play(session.maya, label: "Ouvir Maya")
                    }
                }
                if voice.isLoadingVoice {
                    HStack {
                        ProgressView("Preparando o áudio…")
                        Spacer()
                        Button("Cancelar") { voice.stop() }
                    }
                } else if voice.isUsingLocalVoice {
                    Text("Voz do iPhone · áudio da Maya indisponível")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let feedback = session.feedback {
                    passage(feedback)
                }
                if let message = voice.error ?? practice.error {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                }
                achievements
                Button(action: anotherFlight) {
                    Label(session.variant == .standard ? "Tentar com o voo lotado" : "Tentar o cenário original",
                          systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .font(.headline)
                .accessibilityIdentifier("flight.remix")
            }
            .frame(maxWidth: 490)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func passage(_ feedback: ConversationFeedback) -> some View {
        let turn = session.turns[feedback.index]
        return VStack(alignment: .leading, spacing: 12) {
            Label(practice.attempt.mode == .guided ? "Frase escolhida" : "Sua resposta", systemImage: "quote.bubble.fill")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)
            Text(turn.learner).font(.system(.title3, design: .rounded, weight: .semibold))
            if voice.hasAudio(for: feedback.index) {
                HStack {
                    Button("Ouvir minha gravação", systemImage: "waveform") {
                        voice.playRecording(for: feedback.index)
                    }
                    Spacer()
                    Button("Apagar gravações", systemImage: "trash", role: .destructive) {
                        voice.deleteRecordings()
                    }
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                }
            }
            Text(feedback.strength)
            Divider()
            Text(feedback.improvement)
            HStack {
                Text(feedback.alternative)
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                play(feedback.alternative, label: "Ouvir sugestão")
            }
            .padding(.leading, 12)
            .padding(.vertical, 6)
            .background(.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
            Button(action: replay) {
                Label("Treinar este trecho", systemImage: "gobackward")
            }
            .buttonStyle(FlightButton())
            .accessibilityIdentifier("flight.replay")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(FlightStyle.surface, in: RoundedRectangle(cornerRadius: 22))
    }

    private func play(_ text: String, label: String) -> some View {
        Button {
            voice.speak(text)
        } label: {
            Image(systemName: "speaker.wave.2.fill").frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
    }

    private var achievements: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(practice.attempt.mode == .guided ? "Prática guiada" : "O que você comunicou")
                .font(.system(.title3, design: .rounded, weight: .bold))
            ForEach(ConversationSkill.allCases, id: \.self) { skill in
                if practice.attempt.focus == nil || practice.attempt.focus == skill {
                    let met = practice.attempt.learned.contains(skill)
                    Label(skill.title, systemImage: met ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(met ? Color.primary : .secondary)
                        .accessibilityValue(met ? "Concluído" : "Para praticar")
                }
            }
            if !practice.attempt.learned.isEmpty && practice.canSave {
                Text(practice.attempt.mode == .guided
                     ? "Salvo neste aparelho como prática com frases prontas."
                     : "Progresso salvo neste aparelho · \(practice.attempt.level.label)")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}
