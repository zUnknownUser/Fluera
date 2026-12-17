import SwiftUI

struct ProfileView: View {
    @StateObject private var scene: ProfileScene
    let onSignOut: () -> Void

    init(service: (any ProfileServicing)?, accountDeletion: (any AccountDeleting)?, onSignOut: @escaping () -> Void) {
        _scene = StateObject(wrappedValue: ProfileScene(service: service, accountDeletion: accountDeletion))
        self.onSignOut = onSignOut
    }

    var body: some View {
        ProfileContent(model: scene.presenter, interactor: scene.interactor, onSignOut: onSignOut)
    }
}

private struct ProfileContent: View {
    @ObservedObject var model: ProfilePresenter
    let interactor: ProfileInteractor
    let onSignOut: () -> Void
    @State private var confirmingDelete = false
    @State private var confirmingAccountDelete = false

    var body: some View {
        NavigationStack {
            Form {
                if model.loaded {
                    Section("Perfil") {
                        TextField("Nome", text: $model.name)
                            .disabled(model.busy)
                        Button(model.hasProfile ? "Salvar alterações" : "Criar perfil") {
                            Task { await interactor.save(name: model.name) }
                        }
                        .disabled(!model.canSave)
                        if model.hasProfile {
                            Button("Excluir perfil", role: .destructive) { confirmingDelete = true }
                                .disabled(model.busy)
                        }
                    }
                } else if model.busy {
                    ProgressView("Carregando perfil...")
                } else {
                    Button("Tentar novamente") { Task { await interactor.load() } }
                }
                if let error = model.error {
                    Text(error).foregroundStyle(.red)
                }
                Section {
                    Button("Sair", action: onSignOut).disabled(model.busy)
                    Button("Excluir conta", role: .destructive) { confirmingAccountDelete = true }
                        .disabled(!model.canDeleteAccount)
                }
            }
            .alert("Excluir conta?", isPresented: $confirmingAccountDelete) {
                Button("Cancelar", role: .cancel) { }
                Button("Excluir conta", role: .destructive) { Task { await interactor.deleteAccount() } }
            } message: {
                Text("Isso remove seu perfil e seu login. Você precisará confirmar sua identidade. A exclusão não pode ser desfeita.")
            }
            .navigationTitle("Perfil")
            .task { await interactor.load() }
            .alert("Excluir perfil?", isPresented: $confirmingDelete) {
                Button("Cancelar", role: .cancel) {}
                Button("Excluir perfil", role: .destructive) { Task { await interactor.delete() } }
            } message: {
                Text("Isso remove o perfil do aplicativo, mas não exclui sua conta de login.")
            }
        }
    }
}
