import AVFoundation
import Combine
import Foundation
import Speech
import UIKit
import LearningCore

/// O áudio fica nesta sessão. Somente o texto revisado pela pessoa vai para a conversa.
@MainActor
final class ConversationVoice: NSObject, ObservableObject {
    private enum Phase { case idle, preparing, recording, finishing, loadingVoice, speaking, playing }
    private struct Line {
        let text: String
        let slowly: Bool
    }
    private enum Playback { case maya(Line), learner(Data) }

    var synthesize: (@MainActor (String) async throws -> Data)?

    @Published var transcript = ""
    @Published var error: String?
    @Published private(set) var isPaused = false
    @Published private var failedSpeech: (line: Line, message: String)?
    var speechError: String? { failedSpeech?.message }
    @Published private var phase = Phase.idle
    @Published private var draft: Data?
    @Published private var recordings: [Int: Data] = [:]

    var isPreparing: Bool { phase == .preparing }
    var isRecording: Bool { phase == .recording }
    var isFinishing: Bool { phase == .finishing }
    var isLoadingVoice: Bool { phase == .loadingVoice }
    var isSpeaking: Bool { phase == .speaking }
    var isPlaying: Bool { phase == .playing }
    var hasDraftAudio: Bool { draft != nil }

    private static let audioQueue = DispatchQueue(label: "br.com.fluera.conversation.audio", qos: .userInitiated)
    private var audioSessionRequested = false
    private var interruptions: AnyCancellable?
    private var playingLine: Line?
    private var voiceLoads: [String: Task<Data, Error>] = [:]
    private var voiceCache: [(text: String, audio: Data)] = []
    private var player: AVAudioPlayer?
    private var recorder: AVAudioRecorder?
    private var capture: CaptureFile?
    private var recognizer: SFSpeechRecognizer?
    private var recognition: SFSpeechRecognitionTask?
    private var pending: Task<Void, Never>?

    override init() {
        super.init()
        let notifications = NotificationCenter.default
        interruptions = notifications.publisher(for: AVAudioSession.interruptionNotification)
            .filter { @Sendable note in
                (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            }
            .merge(with: notifications.publisher(for: AVAudioSession.routeChangeNotification)
                .filter { @Sendable note in
                    (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
                })
            .sink { @Sendable [weak self] _ in Task { @MainActor in self?.stop() } }
    }

    func startRecording() {
        guard !isPreparing, !isRecording, !isFinishing else { return }
        stop()
        error = nil
        phase = .preparing
        pending = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let microphone = await AVAudioApplication.requestRecordPermission()
            guard !Task.isCancelled else { return }
            guard microphone else {
                self?.fail("Ative o microfone nos Ajustes ou digite sua resposta.")
                return
            }
            let authorized = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { @Sendable status in
                    continuation.resume(returning: status == .authorized)
                }
            }
            guard !Task.isCancelled else { return }
            guard authorized else {
                self?.fail("Ative o reconhecimento de fala nos Ajustes ou digite sua resposta.")
                return
            }
            await self?.beginRecording()
        }
    }

    private func beginRecording() async {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable else {
            fail("A transcrição em inglês está indisponível. Você pode digitar sua resposta.")
            return
        }
        do {
            try await activateAudio(.record, mode: .default)
            let file = CaptureFile()
            let recorder = try AVAudioRecorder(url: file.url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 22_050,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 48_000
            ])
            recorder.delegate = self
            guard recorder.prepareToRecord() else { throw VoiceError.unavailable }
            try file.protect()
            guard recorder.record(forDuration: 55) else { throw VoiceError.unavailable }
            self.recognizer = recognizer
            self.recorder = recorder
            transcript = ""
            draft = nil
            capture = file
            phase = .recording
        } catch {
            guard !Task.isCancelled else { return }
            fail("Não foi possível gravar. Confira o microfone ou digite sua resposta.")
        }
    }

    // Transcrever o arquivo completo evita que uma pausa no meio da frase encerre a vez.
    func stopRecording() {
        guard isRecording, let capture, let recognizer else { return }
        releaseAudio()
        phase = .finishing
        let url = capture.url
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            guard result?.isFinal == true || error != nil else { return }
            let text = result?.bestTranscription.formattedString
            Task { @MainActor in self?.finishTranscribing(text, for: url) }
        }
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            self?.finishTranscribing(nil, for: url)
        }
    }

    private func finishTranscribing(_ text: String?, for url: URL) {
        guard isFinishing, capture?.url == url else { return }
        stop()
        if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            transcript = text
        } else {
            error = "Não consegui transcrever. Tente de novo ou digite sua resposta."
        }
    }

    @discardableResult
    func speak(_ text: String, slowly: Bool = false) -> Task<Void, Never>? {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }
        return play(.maya(Line(text: line, slowly: slowly)))
    }

    @discardableResult
    func retrySpeech() -> Task<Void, Never>? {
        guard let failedSpeech else { return nil }
        return play(.maya(failedSpeech.line))
    }

    func hasAudio(for index: Int) -> Bool { recordings[index] != nil }
    func playRecording(for index: Int) {
        if let audio = recordings[index] { play(.learner(audio)) }
    }
    func playDraft() {
        if let draft { play(.learner(draft)) }
    }

    @discardableResult
    private func play(_ source: Playback) -> Task<Void, Never>? {
        guard !isRecording, !isFinishing, !isPreparing else { return nil }
        stop()
        error = nil
        let line: Line?
        let loading: Task<Data, Error>
        switch source {
        case .maya(let speech):
            failedSpeech = nil
            line = speech
            loading = loadVoice(for: speech.text)
        case .learner(let recording):
            line = nil
            loading = Task { recording }
        }
        pending = Task { [weak self] in
            do {
                // Uma falha de síntese não deve ativar a sessão de áudio do iPhone.
                let audio = try await loading.value
                guard let self, !Task.isCancelled else { return }
                try await self.activateAudio(.playback, mode: .spokenAudio)
                do {
                    try await self.playAudio(audio, line: line)
                } catch {
                    guard !Task.isCancelled else { return }
                    if let line { self.voiceCache.removeAll { $0.text == line.text } }
                    throw error
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                if let line { self.failSpeech(line, error: error) }
                else { self.fail("Não consegui reproduzir a gravação.") }
            }
        }
        return pending
    }

    private func failSpeech(_ line: Line, error: Error) {
        stop()
        let message: String
        switch error {
        case ConversationFailure.unauthorized:
            message = "Entre novamente para ouvir a voz de Maya."
        case ConversationFailure.limited:
            message = "O limite de áudio foi atingido. Aguarde um pouco e tente de novo."
        case is URLError, ConversationFailure.network:
            message = "Não foi possível baixar o áudio. Confira sua conexão."
        default:
            message = "O áudio de Maya está indisponível. Você pode continuar pelo texto."
        }
        failedSpeech = (line, message)
    }

    // Parar cancela a reprodução. Uma síntese já solicitada pode ser reutilizada
    // pelo botão de repetir, inclusive em outra velocidade. Sair cancela as duas.
    private func loadVoice(for text: String) -> Task<Data, Error> {
        if let clip = MayaSpeech.recording(for: text) { return Task { clip } }
        if let index = voiceCache.firstIndex(where: { $0.text == text }) {
            let entry = voiceCache.remove(at: index)
            voiceCache.append(entry)
            return Task { entry.audio }
        }
        phase = .loadingVoice
        if let job = voiceLoads[text] { return job }
        guard let synthesize, voiceLoads.count < 2 else { return Task { throw VoiceError.unavailable } }
        let job = Task { [weak self] () throws -> Data in
            try Task.checkCancellation()
            defer {
                if !Task.isCancelled { self?.voiceLoads[text] = nil }
            }
            let audio = try await synthesize(text)
            try Task.checkCancellation()
            // O cliente HTTP já validou o cabeçalho WAV e o formato PCM.
            guard let self, (46...1_572_864).contains(audio.count) else { throw VoiceError.unavailable }
            self.voiceCache.append((text, audio))
            while self.voiceCache.count > 32 || self.voiceCache.reduce(0, { $0 + $1.audio.count }) > 10 * 1_024 * 1_024 {
                self.voiceCache.removeFirst()
            }
            return audio
        }
        voiceLoads[text] = job
        return job
    }

    // AVAudioPlayer pode reativar a sessão ao preparar e iniciar a leitura.
    // Todas as operações do player seguem a mesma fila da sessão de áudio.
    private func playAudio(_ audio: Data, line: Line? = nil) async throws {
        let player: AVAudioPlayer = try await withCheckedThrowingContinuation { continuation in
            Self.audioQueue.async {
                continuation.resume(with: Result {
                    let player = try AVAudioPlayer(data: audio)
                    if let line {
                        player.enableRate = true
                        player.rate = line.slowly ? 0.8 : 1
                    }
                    guard player.prepareToPlay() else { throw VoiceError.unavailable }
                    return player
                })
            }
        }
        try Task.checkCancellation()
        self.player = player
        playingLine = line
        phase = line == nil ? .playing : .speaking
        startPlayback(player)
    }

    private func startPlayback(_ player: AVAudioPlayer) {
        Self.audioQueue.async { [weak self] in
            player.delegate = self
            if !player.play() { self?.audioPlayerDidFinishPlaying(player, successfully: false) }
        }
    }

    private func stopPlayback() {
        guard let player else { return }
        self.player = nil
        Self.audioQueue.async {
            player.delegate = nil
            player.stop()
        }
    }

    func pause() {
        if isRecording {
            stopRecording()
        } else if isPreparing || isLoadingVoice {
            stop()
        } else if let player {
            Self.audioQueue.async { player.pause() }
            isPaused = true
        }
    }

    func resume() {
        guard isPaused, let player else { return }
        startPlayback(player)
        isPaused = false
    }

    func stop() {
        pending?.cancel()
        pending = nil
        recognition?.cancel()
        recognition = nil
        recognizer = nil
        playingLine = nil
        stopPlayback()
        releaseAudio()
        if let capture {
            // Só o reconhecimento precisa do arquivo. A reprodução usa o AAC em memória.
            draft = try? Data(contentsOf: capture.url)
            self.capture = nil
        }
        isPaused = false
        phase = .idle
    }

    // A fila preserva a ordem ativar → parar → reativar mesmo ao interromper Maya
    // antes da primeira ativação terminar. A interface nunca espera pela fila.
    private func activateAudio(_ category: AVAudioSession.Category, mode: AVAudioSession.Mode) async throws {
        try Task.checkCancellation()
        #if compiler(>=6.2)
        let bluetooth = AVAudioSession.CategoryOptions.allowBluetoothHFP
        #else
        let bluetooth = AVAudioSession.CategoryOptions.allowBluetooth
        #endif
        audioSessionRequested = true
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Self.audioQueue.async {
                continuation.resume(with: Result {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(category, mode: mode, options: category == .record ? bluetooth : [])
                    try session.setActive(true)
                })
            }
        }
        try Task.checkCancellation()
    }

    private func releaseAudio() {
        recorder?.delegate = nil
        recorder?.stop()
        recorder = nil
        guard audioSessionRequested else { return }
        audioSessionRequested = false
        Self.audioQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func fail(_ message: String) {
        stop()
        error = message
    }

    func commitDraft(for index: Int) {
        stop()
        failedSpeech = nil
        recordings[index] = draft
        draft = nil
        transcript = ""
        error = nil
    }

    func discardDraft() {
        stop()
        draft = nil
        transcript = ""
        error = nil
    }

    func deleteRecordings(from index: Int = 0) {
        stop()
        draft = nil
        recordings = recordings.filter { $0.key < index }
    }

    func cleanup() {
        discardDraft()
        failedSpeech = nil
        recordings.removeAll()
        for job in voiceLoads.values { job.cancel() }
        voiceLoads.removeAll()
        voiceCache.removeAll()
    }
}

// Os callbacks podem chegar depois de uma interrupção ou do início de outra fala.
extension ConversationVoice: AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let url = recorder.url
        Task { @MainActor [weak self] in
            guard let self, self.recorder?.url == url else { return }
            if flag {
                self.stopRecording()
            } else {
                self.fail("Não consegui gravar. Tente novamente ou digite sua resposta.")
                self.draft = nil
            }
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        audioRecorderDidFinishRecording(recorder, successfully: false)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identifier = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let current = self.player, ObjectIdentifier(current) == identifier else { return }
            if !flag, let line = self.playingLine {
                self.voiceCache.removeAll { $0.text == line.text }
                self.failSpeech(line, error: VoiceError.unavailable)
                return
            }
            self.stop()
            if !flag { self.error = "Não consegui reproduzir a gravação." }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        audioPlayerDidFinishPlaying(player, successfully: false)
    }
}

/// Maya só usa gravações da Lucy incluídas no app ou recebidas do servidor.
enum MayaSpeech {
    static func recording(for text: String) -> Data? {
        guard let phrase = FlightPhrase.allCases.first(where: { $0.text == text }) else { return nil }
        return NSDataAsset(name: "Maya_" + phrase.rawValue)?.data
    }
}

private enum VoiceError: Error { case unavailable }

private final class CaptureFile {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")

    func protect() throws {
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var file = url
        try file.setResourceValues(values)
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}
