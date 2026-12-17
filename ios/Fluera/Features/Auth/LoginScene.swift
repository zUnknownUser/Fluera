import SwiftUI

@MainActor
protocol ProviderAuthenticating {
    func signInWithGoogle() async throws
    func signInWithApple() async throws
}

extension AuthSession: ProviderAuthenticating {}

enum LoginProvider { case google, apple }
enum LoginResponse { case loading, finished, cancelled, failure }

@MainActor
protocol LoginPresenting {
    func present(_ response: LoginResponse)
}

@MainActor
final class LoginPresenter: ObservableObject, LoginPresenting {
    @Published private(set) var busy = false
    @Published var errorMessage: String?

    func present(_ response: LoginResponse) {
        switch response {
        case .loading:
            busy = true
            errorMessage = nil
        case .finished, .cancelled:
            busy = false
        case .failure:
            busy = false
            errorMessage = "Não foi possível concluir. Tente novamente."
        }
    }
}

@MainActor
final class LoginInteractor {
    private let authenticator: any ProviderAuthenticating
    private let presenter: any LoginPresenting
    private var busy = false

    init(authenticator: any ProviderAuthenticating, presenter: any LoginPresenting) {
        self.authenticator = authenticator
        self.presenter = presenter
    }

    func signIn(_ provider: LoginProvider) async {
        guard !busy else { return }
        busy = true
        presenter.present(.loading)
        defer { busy = false }
        do {
            switch provider {
            case .google: try await authenticator.signInWithGoogle()
            case .apple: try await authenticator.signInWithApple()
            }
            presenter.present(.finished)
        } catch is CancellationError {
            presenter.present(.cancelled)
        } catch {
            presenter.present(.failure)
        }
    }
}

@MainActor
final class LoginScene: ObservableObject {
    let presenter: LoginPresenter
    let interactor: LoginInteractor

    init(authenticator: any ProviderAuthenticating) {
        let presenter = LoginPresenter()
        self.presenter = presenter
        self.interactor = LoginInteractor(authenticator: authenticator, presenter: presenter)
    }
}

struct LoginSceneView: View {
    @StateObject private var scene: LoginScene
    private let emailAuthenticator: any EmailAuthenticating

    init(session: AuthSession) {
        _scene = StateObject(wrappedValue: LoginScene(authenticator: session))
        emailAuthenticator = session
    }

    var body: some View {
        LoginSceneContent(presenter: scene.presenter, interactor: scene.interactor, emailAuthenticator: emailAuthenticator)
    }
}

private struct LoginSceneContent: View {
    @ObservedObject var presenter: LoginPresenter
    let interactor: LoginInteractor
    let emailAuthenticator: any EmailAuthenticating
    @State private var showingEmail = false

    var body: some View {
        LoginView(
            isBusy: presenter.busy,
            onApple: { Task { await interactor.signIn(.apple) } },
            onGoogle: { Task { await interactor.signIn(.google) } },
            onEmail: { showingEmail = true }
        )
        .sheet(isPresented: $showingEmail) { EmailAuthView(authenticator: emailAuthenticator) }
        .overlay {
            if presenter.busy {
                ProgressView("Aguarde...").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .alert("Não foi possível concluir", isPresented: Binding(get: { presenter.errorMessage != nil }, set: { if !$0 { presenter.errorMessage = nil } })) {
            Button("OK", role: .cancel) { presenter.errorMessage = nil }
        } message: {
            Text(presenter.errorMessage ?? "")
        }
    }
}
