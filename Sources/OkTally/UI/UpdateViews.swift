// Sources/OkTally/UI/UpdateViews.swift
import SwiftUI

extension UpdateFailure {
    var message: String {
        switch self {
        case .network: return L("Não deu para verificar agora. Confira a conexão e tente de novo.")
        case .invalidSignature: return L("A versão baixada não tem a assinatura do OkTally e não foi instalada.")
        case .notWritable: return L("Mova o OkTally para a pasta Aplicativos para ele poder se atualizar.")
        case .other(let detail): return detail
        }
    }
}

/// As cores da marca, escurecidas no tema claro: puras, elas somem sobre fundo branco.
private enum UpdateInk {
    static let notice = ThemeColor(light: Color(hex: 0x9A4D00), dark: Theme.Brand.heatOrange)
    static let done = ThemeColor(light: Color(hex: 0x00658A), dark: Theme.accent)
}

// MARK: - Menu

/// O que o topo do menu diz sobre uma atualização. `nil` = nada: procurar, estar em dia e
/// ficar sem internet não são assunto de quem abriu o menu para ver as cotas.
struct UpdateBadge: Equatable {
    let text: String
    let symbol: String
    let help: String
    /// O clique instala. `false` = só informa.
    let isButton: Bool

    init?(_ phase: UpdateController.Phase) {
        switch phase {
        case .idle, .checking, .failed(.network), .failed(.other):
            return nil
        case .available(let release):
            text = LF("Atualizar para a %@", release.version)
            symbol = "arrow.down.circle.fill"
            help = L("Baixa, confere a assinatura e reinicia o OkTally.")
            isButton = true
        case .downloading(_, let progress):
            text = progress.map { LF("Baixando %d%%", Int($0 * 100)) } ?? L("Baixando…")
            symbol = "arrow.down.circle"
            help = L("A versão nova está sendo baixada.")
            isButton = false
        case .ready(let release):
            text = LF("%@ pronta · reiniciar", release.version)
            symbol = "arrow.clockwise.circle.fill"
            help = L("Clique para reiniciar já. Com a atualização automática ligada, isso acontece sozinho quando você fechar o menu.")
            isButton = true
        case .installing:
            text = L("Reiniciando…")
            symbol = "arrow.clockwise.circle"
            help = ""
            isButton = false
        case .failed(let failure):
            text = failure == .notWritable ? L("Mova para Aplicativos") : L("Atualização recusada")
            symbol = "exclamationmark.triangle.fill"
            help = failure.message
            isButton = false
        }
    }
}

struct UpdateBadgeView: View {
    @ObservedObject var updates: UpdateController

    var body: some View {
        if let badge = UpdateBadge(updates.phase) {
            if badge.isButton {
                Button(action: updates.installNow) { capsule(badge) }
                    .buttonStyle(.plain)
                    .help(badge.help)
            } else {
                capsule(badge).help(badge.help)
            }
        }
    }

    private func capsule(_ badge: UpdateBadge) -> some View {
        Label(badge.text, systemImage: badge.symbol)
            .font(.system(size: 10, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(Theme.Brand.heatOrange.opacity(0.18)))
            .foregroundStyle(UpdateInk.notice)
    }
}

/// Aparece no topo do menu depois que o app se atualizou, até alguém fechar.
struct UpdatedNotice: View {
    @ObservedObject var updates: UpdateController

    var body: some View {
        if let version = updates.justUpdatedTo {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                HStack {
                    Label(LF("Atualizado para a %@", version), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(UpdateInk.done)
                    Spacer()
                    Button(action: updates.dismissNotice) {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(L("Fechar"))
                }
                ForEach(WhatsNew.lines, id: \.self) { line in
                    Text(line)
                        .font(Theme.Font.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.accent.opacity(0.10))
            Divider()
        }
    }
}

// MARK: - Preferências

struct UpdatesSection: View {
    @ObservedObject var updates: UpdateController

    var body: some View {
        Section(L("Atualizações")) {
            HStack(spacing: Theme.Space.sm) {
                Text(LF("Versão %@", updates.currentVersion))
                Spacer()
                status
            }
            Toggle(isOn: $updates.automatic) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Atualizar sozinho"))
                    Text(L("Baixa em segundo plano e reinicia o OkTally quando nenhuma janela dele estiver aberta. Suas contas continuam conectadas."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            HStack(spacing: Theme.Space.sm) {
                Button(L("Verificar agora"), action: updates.checkNow)
                    .disabled(!canCheck)
                if let lastCheck = updates.lastCheck {
                    Text(LF("Última verificação: %@", lastCheck.formatted(Self.relative)))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        Section(LF("O que mudou na %@", WhatsNew.version)) {
            ForEach(WhatsNew.lines, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
        }
    }

    /// No idioma da tela, que nem sempre é o do sistema: o app só fala português e inglês.
    private static let relative = Date.RelativeFormatStyle(
        presentation: .named,
        locale: Locale(identifier: AppResources.bundle.preferredLocalizations.first ?? "pt")
    )

    private var canCheck: Bool {
        switch updates.phase {
        case .idle, .available, .failed: return true
        case .checking, .downloading, .ready, .installing: return false
        }
    }

    @ViewBuilder
    private var status: some View {
        switch updates.phase {
        case .idle:
            if updates.lastCheck != nil {
                Label(L("Em dia"), systemImage: "checkmark").foregroundStyle(.secondary)
            }
        case .checking:
            ProgressView().controlSize(.small)
            Text(L("Procurando…")).foregroundStyle(.secondary)
        case .available(let release):
            Button(LF("Atualizar para a %@", release.version), action: updates.installNow)
                .buttonStyle(.borderedProminent)
        case .downloading(let release, let progress):
            Text(release.map { LF("Baixando a %@", $0.version) } ?? L("Baixando…")).foregroundStyle(.secondary)
            ProgressView(value: progress).frame(width: 90)
        case .ready(let release):
            Button(LF("Instalar a %@ agora", release.version), action: updates.installNow)
                .buttonStyle(.borderedProminent)
        case .installing:
            Text(L("Reiniciando…")).foregroundStyle(.secondary)
        case .failed(let failure):
            Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(UpdateInk.notice)
                .multilineTextAlignment(.trailing)
        }
    }
}
