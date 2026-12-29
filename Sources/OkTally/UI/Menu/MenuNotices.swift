import SwiftUI

/// O que aparece em cima do menu de vez em quando: a novidade depois de uma atualização e a
/// pergunta de abrir com o Mac.
struct MenuNotices: View {
    @ObservedObject var appModel: AppModel
    var addKiro: () -> Void = {}

    var body: some View {
        if let kiro = appModel.kiroSwitch { KiroSwitchCard(kiro: kiro, add: addKiro) }
        if let updates = appModel.updates { UpdatedCard(updates: updates) }
        if let loginItem = appModel.loginItem { LoginItemCard(loginItem: loginItem) }
    }
}

private struct NoticeCard<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        content
            .padding(.horizontal, zoom(24))
            .padding(.vertical, zoom(16))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ok.raise)
            .overlay(alignment: .bottom) { Rule() }
    }
}

private struct UpdatedCard: View {
    @ObservedObject var updates: UpdateController
    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        if let version = updates.justUpdatedTo {
            NoticeCard {
                VStack(alignment: .leading, spacing: zoom(7)) {
                    HStack {
                        Text(LF("Atualizado para a %@", version)).okTitle(15.5)
                        Spacer()
                        OkIconButton(icon: .close, label: L("Fechar"), size: 24, iconSize: 12, action: updates.dismissNotice)
                    }
                    ForEach(WhatsNew.lines, id: \.self) { line in
                        Text(line).font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

private struct KiroSwitchCard: View {
    @ObservedObject var kiro: KiroSwitch
    let add: () -> Void
    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        if kiro.isAsking, let other = kiro.other {
            NoticeCard {
                HStack(spacing: zoom(14)) {
                    VStack(alignment: .leading, spacing: zoom(2)) {
                        Text(L("O Kiro trocou de conta")).font(OkFont.text(13.5, 570))
                        Text(other.email.map { LF("%@ ainda não está no OkTally. O número daqui é da conta anterior.", $0) }
                             ?? L("Ela ainda não está no OkTally. O número daqui é da conta anterior."))
                            .font(OkFont.text(12.5)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    OkButton(title: L("Agora não"), height: 28, size: 12.5) { kiro.dismiss() }
                    OkButton(title: L("Adicionar"), solid: true, height: 28, size: 12.5, action: add)
                }
            }
        }
    }
}

private struct LoginItemCard: View {
    @ObservedObject var loginItem: LoginItemController
    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        if loginItem.isAsking {
            NoticeCard {
                HStack(spacing: zoom(14)) {
                    VStack(alignment: .leading, spacing: zoom(2)) {
                        Text(L("Abrir o OkTally junto com o Mac?")).font(OkFont.text(13.5, 570))
                        Text(L("Fechado, ele não guarda seu histórico nem avisa quando uma cota está acabando."))
                            .font(OkFont.text(12.5)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    OkButton(title: L("Agora não"), height: 28, size: 12.5) { loginItem.answer(false) }
                    OkButton(title: L("Abrir junto"), solid: true, height: 28, size: 12.5) { loginItem.answer(true) }
                }
            }
        }
    }
}

/// No rodapé do menu, quando há uma versão nova.
struct UpdateChip: View {
    @ObservedObject var updates: UpdateController
    @Environment(\.ok) private var ok

    var body: some View {
        if let badge = UpdateBadge(updates.phase) {
            if badge.isButton {
                OkButton(title: badge.text, solid: true, height: 26, padding: 10, size: 12, action: updates.installNow).help(badge.help)
            } else {
                Text(badge.text).font(OkFont.text(12, 540)).foregroundStyle(ok.ink2).lineLimit(1).fixedSize().help(badge.help)
            }
        }
    }
}
