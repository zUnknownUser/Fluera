import SwiftUI

enum ProfilePanel: String, Identifiable {
    case theme, icon, deleteProfile, deleteAccount
    var id: Self { self }

    var title: String {
        switch self {
        case .theme: "Tema"
        case .icon: "Ícone do app"
        case .deleteProfile, .deleteAccount: ""
        }
    }

    var height: CGFloat {
        switch self {
        case .theme: 400
        case .icon: 500
        case .deleteAccount, .deleteProfile: 460
        }
    }
}

struct AppearanceSettings: View {
    @Binding var panel: ProfilePanel?
    let icon: FlueraIcon
    @AppStorage(FlueraTheme.key) private var theme = FlueraTheme.system
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Aparência")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 8)
            row(.theme, value: theme.title) {
                Image(systemName: theme.symbol)
                    .foregroundStyle(.blue)
                    .frame(width: 32, height: 32)
                    .background(.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            }
            Divider()
            row(.icon, value: icon.title) {
                IconArtwork(icon: icon)
                    .frame(width: 32, height: 32)
                    .clipShape(.rect(cornerRadius: 8))
            }
        }
        .padding(20)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }

    private func row<Artwork: View>(_ destination: ProfilePanel, value: String,
                                    @ViewBuilder artwork: () -> Artwork) -> some View {
        Button { panel = destination } label: {
            HStack(spacing: 12) {
                artwork().accessibilityHidden(true)
                let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                layout {
                    Text(destination.title).font(.body.weight(.medium))
                    if typeSize < .xxLarge { Spacer(minLength: 4) }
                    Text(value).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(destination.title)
        .accessibilityValue(value)
    }
}

struct ProfileSheet: View {
    let panel: ProfilePanel
    let icon: FlueraIcon
    let confirm: (DeletionTarget) -> Void
    @AppStorage(FlueraTheme.key) private var theme = FlueraTheme.system
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ZStack(alignment: .leading) {
                    Text(panel.title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 44)
                        .frame(maxWidth: .infinity)
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.bold())
                            .frame(width: 36, height: 36)
                            .background(.quaternary, in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Fechar")
                }
                switch panel {
                case .theme:
                    ThemePicker()
                case .icon:
                    AppIconPicker(current: icon)
                case .deleteProfile, .deleteAccount:
                    let target: DeletionTarget = panel == .deleteProfile ? .profile : .account
                    DeletionConfirmation(target: target) { confirm(target) }
                }
            }
            .frame(maxWidth: 480)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        .presentationDetents(typeSize >= .xxLarge ? [.large] : [.height(panel.height), .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(theme.scheme)
        .presentationBackground(.background.opacity(0.94))
    }
}
