import SwiftUI
import LearningCore

struct ConversationRoom: View {
    @ObservedObject var practice: ConversationPresenter
    let interactor: ConversationInteractor
    @StateObject private var voice = ConversationVoice()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pending: Task<Void, Never>?
    @State private var exitPrompt = false
    @State private var recordingNotice = false
    @State private var recordingExplained = false
    @State private var typing = false
    @State private var reviewingExample = false
    @FocusState private var editing: Bool

    private var capturing: Bool { voice.isRecording || voice.isFinishing || voice.isPreparing }
    private var output: Bool { voice.isSpeaking || voice.isPlaying }
    private var isLive: Bool { practice.attempt.mode == .live }
    private var composing: Bool { typing || voice.hasDraftAudio || !voice.transcript.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            header
            if practice.stage == .summary {
                ConversationSummary(practice: practice, voice: voice, replay: replay, anotherFlight: anotherFlight)
            } else {
                conversation
            }
        }
        .background(FlightStyle.background.ignoresSafeArea())
        .interactiveDismissDisabled()
        .tint(FlightStyle.accent)
        .onAppear {
            voice.synthesize = interactor.synthesizer
            speakLine()
        }
        .onDisappear { cancelPending(); voice.cleanup() }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .background {
                cancelPending()
                voice.stop()
            }
        }
        .confirmationDialog("Sair da conversa?", isPresented: $exitPrompt, titleVisibility: .visible) {
            if practice.attempt.canFinish {
                Button("Encerrar e ver resumo") {
                    cancelPending()
                    voice.discardDraft()
                    interactor.finish()
                }
            }
            Button("Sair sem salvar", role: .destructive) { leave() }
            Button("Continuar", role: .cancel) {}
        } message: {
            Text("A resposta que você ainda não enviou será descartada.")
        }
        .alert("Falar com Maya", isPresented: $recordingNotice) {
            Button("Usar microfone") {
                recordingExplained = true
                voice.startRecording()
            }
            Button("Digitar", role: .cancel) { typeAnswer() }
        } message: {
            Text("O iOS pode usar os servidores da Apple para transcrever. Você pode revisar o texto antes de enviá-lo à IA. O Fluera apaga as gravações ao sair do treino.")
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if practice.stage != .summary {
                Button {
                    if !practice.attempt.canFinish && !capturing && !composing && !practice.busy { leave() }
                    else { exitPrompt = true }
                } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Sair da conversa")
            }
            Text(practice.stage == .summary ? "Resumo" : practice.attempt.rehearsal != nil
                 ? "Treinar trecho" : (isLive ? "Maya · Heathrow" : "Prática guiada"))
                .font(.system(.headline, design: .rounded, weight: .bold))
                .frame(maxWidth: .infinity)
            if practice.stage == .summary {
                Button("Concluir") { leave() }
                    .font(.headline)
                    .accessibilityIdentifier("flight.done")
                    .frame(minHeight: 44)
            } else {
                Menu {
                    Button(practice.captions ? "Ocultar legenda" : "Mostrar legenda", systemImage: "captions.bubble") {
                        practice.captions.toggle()
                    }
                    if isLive {
                        Button("Apagar gravações", systemImage: "trash", role: .destructive) {
                            voice.deleteRecordings()
                        }
                        .disabled(capturing || practice.busy)
                    }
                    Button("Encerrar e ver resumo", systemImage: "checkmark.circle") { exitPrompt = true }
                        .disabled(!practice.attempt.canFinish)
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Opções da conversa")
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    if editing {
                        HStack(spacing: 10) {
                            Image(.mayaAirport).resizable().frame(width: 48, height: 48)
                                .clipShape(Circle()).accessibilityHidden(true)
                            Text(status).font(.headline)
                        }
                        .id("maya")
                    } else {
                        portrait
                    }
                    if let focus = practice.attempt.focus {
                        Text(focus.title).font(.subheadline.bold())
                    }
                    if practice.captions || voiceOver || voice.error != nil || voice.speechError != nil {
                        Text(practice.attempt.session.maya)
                            .font(.system(.title3, design: .rounded, weight: .semibold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8)
                    }
                    audioControls
                    SpeechRetry(voice: voice)
                        .disabled(capturing || practice.busy)
                    if let error = voice.error ?? practice.error {
                        VStack(spacing: 6) {
                            Text(error).font(.callout).multilineTextAlignment(.center)
                            if practice.error != nil && isLive && !practice.attempt.canFinish {
                                Button("Iniciar prática guiada offline") { restart(.guided, variant: practice.attempt.session.variant) }
                            }
                        }
                    }
                    if practice.attempt.help > 0 {
                        hint.id("hint")
                    } else if let rehearsal = practice.attempt.rehearsal, isLive {
                        Text(rehearsal.improvement)
                            .font(.callout).multilineTextAlignment(.center)
                            .padding(.horizontal, 10)
                    } else if isLive && !editing && practice.error == nil && voice.error == nil && voice.speechError == nil {
                        Label("Edimburgo antes das 18h", systemImage: "airplane.arrival")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    if !isLive {
                        guidedAnswers
                    }
                }
                .frame(maxWidth: 490)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: practice.attempt.help) { _, help in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                    proxy.scrollTo(help > 0 ? "hint" : "maya", anchor: help > 0 ? .bottom : .top)
                }
            }
            .onChange(of: practice.attempt.session.turns.count) { _, _ in proxy.scrollTo("maya", anchor: .top) }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isLive { input }
            }
        }
    }

    private var portrait: some View {
        Image(.mayaAirport)
            .resizable().scaledToFill()
            .frame(height: 304, alignment: .center)
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, FlightStyle.ink.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 84)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 9) {
                    if practice.busy || voice.isPreparing || voice.isFinishing || voice.isLoadingVoice {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: voice.isPaused ? "pause.fill" : "waveform")
                            .symbolEffect(.variableColor.iterative, options: .repeating,
                                          isActive: !reduceMotion && !voice.isPaused && (output || voice.isRecording))
                    }
                    Text(status)
                        .font(.system(.headline, design: .rounded))
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white)
                .padding(.bottom, 18)
            }
            .clipShape(.rect(cornerRadius: 28))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(status)
            .id("maya")
    }

    private var status: String {
        if practice.busy { return "Maya está pensando…" }
        if voice.isLoadingVoice { return "Preparando o áudio…" }
        if voice.isPreparing { return "Preparando o microfone…" }
        if voice.isRecording { return "Gravando · toque para parar" }
        if voice.isFinishing { return "Transcrevendo…" }
        if voice.isPaused { return "Áudio pausado" }
        if voice.isPlaying { return "Sua gravação" }
        if voice.isSpeaking { return reviewingExample ? "Ouvindo o exemplo" : "Maya está falando" }
        if !isLive { return "Escolha uma resposta" }
        return composing ? "Confira sua resposta" : "Sua vez de falar"
    }

    private var audioControls: some View {
        HStack(spacing: 10) {
            Button {
                if voice.isLoadingVoice { voice.stop() }
                else if voice.isPaused { voice.resume() }
                else if output { voice.pause() }
                else { speakLine(automatic: false) }
            } label: {
                Image(systemName: voice.isLoadingVoice ? "stop.fill" : voice.isPaused ? "play.fill" : (output ? "pause.fill" : "arrow.counterclockwise"))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(voice.isLoadingVoice ? "Cancelar áudio" : voice.isPaused ? "Continuar" : (output ? "Pausar" : "Ouvir de novo"))
            Button { speakLine(automatic: false, slowly: true) } label: {
                Label("Mais devagar", systemImage: "tortoise.fill").frame(minHeight: 44)
            }
            .disabled(voice.isLoadingVoice)
            Button { practice.captions.toggle() } label: {
                Image(systemName: practice.captions ? "captions.bubble.fill" : "captions.bubble")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(practice.captions ? "Ocultar legenda" : "Mostrar legenda")
        }
        .font(.subheadline.bold())
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .padding(.horizontal, 8)
        .background(FlightStyle.surface, in: Capsule())
        .disabled(capturing || practice.busy)
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Pista", systemImage: "lightbulb.fill").font(.headline)
            Text(practice.attempt.session.hint).font(.callout)
            if practice.attempt.help >= 2 { Text(practice.attempt.session.starter).bold() }
            if practice.attempt.help == 3 {
                Button {
                    reviewingExample = true
                    voice.speak(practice.attempt.session.example, slowly: true)
                } label: {
                    Label(practice.attempt.session.example, systemImage: "speaker.wave.2.fill")
                        .multilineTextAlignment(.leading)
                }
                .disabled(capturing || practice.busy)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 18))
    }

    private var guidedAnswers: some View {
        VStack(spacing: 10) {
            ForEach(Array(practice.attempt.choices.enumerated()), id: \.offset) { index, line in
                Button { submit(line) } label: {
                    HStack {
                        Text(line).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .padding(16)
                    .background(FlightStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                }
                .accessibilityIdentifier("flight.choice.\(index)")
            }
            helpButton
        }
    }

    @ViewBuilder private var input: some View {
        VStack(spacing: 8) {
            if practice.busy {
                Button("Cancelar envio") { cancelPending() }.frame(minHeight: 52)
            } else if composing && !capturing {
                composer
            } else {
                HStack(alignment: .center, spacing: 10) {
                    helpButton.frame(maxWidth: .infinity)
                    Button { record() } label: {
                        Image(systemName: voice.isRecording ? "stop.fill" : "mic.fill")
                            .font(.title).foregroundStyle(.white)
                            .frame(width: 72, height: 72)
                            .background(voice.isRecording ? Color.red : FlightStyle.blue, in: Circle())
                            .padding(6).background(.blue.opacity(0.13), in: Circle())
                    }
                    .disabled(voice.isPreparing || voice.isFinishing)
                    .accessibilityLabel(voice.isRecording ? "Parar e transcrever" : "Gravar resposta")
                    Button { typeAnswer() } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "keyboard").font(.title2)
                            Text("Digitar").font(.caption.bold())
                        }.frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .disabled(capturing)
                    .accessibilityIdentifier("flight.keyboard")
                }
                Text(voice.isRecording ? "Até 55 segundos. Você decide quando enviar." :
                        "Resposta \(practice.attempt.session.turns.count + 1) de até \(ConversationSession.maxTurns)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 490)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private var helpButton: some View {
        Button {
            editing = false
            if practice.attempt.help < 3 { interactor.revealHint() }
            if practice.attempt.help == 3 {
                reviewingExample = true
                voice.speak(practice.attempt.session.example, slowly: true)
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: "lightbulb").font(.title2)
                Text(["Ajuda", "Início da frase", "Ouvir exemplo", "Repetir exemplo"][practice.attempt.help])
                    .font(.caption.bold())
            }
            .frame(minHeight: 50)
        }
        .disabled(capturing || practice.busy)
        .accessibilityIdentifier("flight.help")
    }

    private var composer: some View {
        let length = voice.transcript.unicodeScalars.count
        let tooLong = length > ConversationSession.maxLearnerLength
        return VStack(spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                TextField("Responda em inglês", text: $voice.transcript, axis: .vertical)
                    .focused($editing)
                    .lineLimit(1...4)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("flight.text")
                Button { submit(voice.transcript) } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.largeTitle).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Enviar resposta")
                .accessibilityIdentifier("flight.send")
                .disabled(tooLong || voice.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            HStack {
                if voice.hasDraftAudio {
                    Button("Ouvir", systemImage: "play.fill") { voice.playDraft() }
                }
                Button(voice.hasDraftAudio ? "Descartar" : "Cancelar") {
                    voice.discardDraft()
                    typing = false
                }
                Spacer()
                if length > 400 {
                    Text("\(length)/500").foregroundStyle(tooLong ? Color.red : Color.secondary)
                }
                helpButton
            }
            .font(.subheadline)
        }
    }

    private func record() {
        if voice.isRecording { voice.stopRecording() }
        else if recordingExplained { voice.startRecording() }
        else {
            voice.stop()
            recordingNotice = true
        }
    }

    private func typeAnswer() {
        voice.stop()
        typing = true
        editing = true
    }

    private func submit(_ text: String) {
        guard pending == nil else { return }
        editing = false
        voice.stop()
        pending = Task {
            let index = practice.attempt.session.turns.count
            let accepted = await interactor.submit(text)
            guard !Task.isCancelled else { return }
            pending = nil
            if accepted {
                voice.commitDraft(for: index)
                typing = false
                speakLine()
            }
        }
    }

    private func cancelPending() {
        pending?.cancel()
        pending = nil
        interactor.cancel()
    }

    private func speakLine(automatic: Bool = true, slowly: Bool = false) {
        guard !automatic || (!voiceOver && phase == .active) else { return }
        reviewingExample = false
        voice.speak(practice.attempt.session.maya, slowly: slowly)
    }

    private func replay() {
        guard let index = practice.attempt.session.feedback?.index else { return }
        voice.deleteRecordings(from: index)
        voice.discardDraft()
        typing = false
        interactor.replay()
        speakLine()
    }

    private func anotherFlight() {
        restart(practice.attempt.mode, variant: practice.attempt.session.variant == .standard ? .challenge : .standard)
    }

    private func restart(_ mode: ConversationAttempt.Mode, variant: ConversationVariant) {
        voice.cleanup()
        typing = false
        interactor.begin(mode, variant: variant)
        voice.synthesize = interactor.synthesizer
        speakLine()
    }

    private func leave() {
        cancelPending()
        voice.cleanup()
        dismiss()
    }
}

struct SpeechRetry: View {
    @ObservedObject var voice: ConversationVoice

    var body: some View {
        if let message = voice.speechError {
            VStack(spacing: 4) {
                Text(message).font(.callout).multilineTextAlignment(.center)
                Button("Tentar ouvir de novo", systemImage: "arrow.clockwise") {
                    voice.retrySpeech()
                }
                .font(.subheadline.bold())
                .frame(minHeight: 44)
                .accessibilityIdentifier("flight.audio.retry")
            }
            .frame(maxWidth: .infinity)
        }
    }
}
