import SwiftUI
import OSLog

@main
struct FlueraApp: App {
    private let services: AppServices?

    init() {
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
            // Apenas o host do processo. Nenhuma tela ou chamada de rede nesta etapa.
            EmptyView()
        }
    }
}
