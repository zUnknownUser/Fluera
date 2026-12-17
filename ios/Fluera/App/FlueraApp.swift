import SwiftUI
import OSLog
import FirebaseCore
import GoogleSignIn

@main
struct FlueraApp: App {
    private let services: AppServices?

    init() {
        FirebaseApp.configure()
        do {
            services = try AppServices.configured(in: .main)
        } catch {
            services = nil
            Logger(subsystem: "br.com.fluera.app", category: "Configuration")
                .error("Origem da API inválida. Cliente desabilitado.")
        }
    }

    var body: some Scene {
        WindowGroup {
            FlueraRoot(services: services)
                .modifier(FlueraPresentation())
                .onOpenURL { url in _ = GIDSignIn.sharedInstance.handle(url) }
        }
    }
}

private struct FlueraRoot: View {
    @StateObject private var session = AuthSession(client: FirebaseAuthenticationClient())
    let services: AppServices?

    private var profileService: (any ProfileServicing)? {
        guard let client = services?.account else { return nil }
        return AccountProfileService(client: client)
    }
    
    var body: some View {
        Group {
            if session.signedIn {
                let profile = profileService
                let deletion: (any AccountDeleting)? = profile.map { AccountDeletionCoordinator(profile: $0, identity: FirebaseIdentityDeletion()) }
                HomeView(
                    service: profile, accountDeletion: deletion,
                    conversation: .authenticated(client: services?.conversation)
                ) { Task { await session.signOut() } }
                    .environmentObject(session)
            } else {
                LoginSceneView(session: session)
            }
        }
        .overlay { if session.busy { ProgressView("Aguarde...").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) } }
        .onAppear { session.start() }
        .onDisappear { session.stop() }
        .alert("Não foi possível concluir", isPresented: Binding(get: { session.errorMessage != nil }, set: { if !$0 { session.errorMessage = nil } })) {
            Button("OK", role: .cancel) { session.errorMessage = nil }
        } message: {
            Text(session.errorMessage ?? "")
        }
    }
}
