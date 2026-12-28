import SwiftUI

/// A primeira vez: o que já está logado neste Mac acende sozinho, e um toque deixa de fora.
struct MenuWelcome: View {
    @ObservedObject var appModel: AppModel
    let actions: AppActions
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var left: Set<String> = []

    var body: some View {
        let lanes = appModel.lanes(now: moment.now), found = lanes.filter { $0.state != .waiting && !$0.needsLogin }, isLooking = lanes.contains { $0.state == .waiting }
        let chosen = found.filter { !left.contains($0.id) }.count
        VStack(alignment: .leading, spacing: 0) {
            Text(title(found.count, isLooking)).okTitle(21).accessibilityAddTraits(.isHeader)
            Text(found.isEmpty ? (isLooking ? L("Cursor, Claude Code, Devin e outros programas que já estão logados aqui.") : L("Entre no Claude, no Codex, no Cursor ou em outro, e o quanto resta aparece aqui."))
                 : L("Elas já estão logadas em outros apps. Toque para deixar alguma de fora."))
                .font(OkFont.text(13.5)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true).padding(.top, zoom(5))
            ScrollView(showsIndicators: false) {
                VStack(spacing: zoom(8)) { ForEach(found) { row($0) } }.padding(1)
            }
            .padding(.top, zoom(18))
            Spacer(minLength: zoom(12))
            Text(L("Claude, Codex e SuperGrok entram pelo navegador. OpenRouter e outros, com uma chave. Dá para fazer depois."))
                .font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
            HStack {
                OkButton(title: found.isEmpty ? L("Adicionar conta") : L("Adicionar outra"), icon: .plus, solid: found.isEmpty && !isLooking, height: 36, padding: 15) {
                    appModel.finishWelcome(leaving: left)
                    actions.addAccount()
                }
                Spacer()
                OkButton(title: action(chosen), solid: !found.isEmpty, height: 36, padding: 20) { appModel.finishWelcome(leaving: left) }
            }
            .padding(.top, zoom(16))
        }
        .padding(zoom(26))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func title(_ count: Int, _ isLooking: Bool) -> String {
        switch count {
        case 0: return isLooking ? L("Procurando contas neste Mac…") : L("Nenhuma conta neste Mac ainda.")
        case 1: return L("Achei uma conta neste Mac.")
        default: return LF("Achei %d contas neste Mac.", count)
        }
    }

    private func action(_ count: Int) -> String {
        switch count {
        case 0: return L("Continuar sem ligar")
        case 1: return L("Ligar uma")
        default: return LF("Ligar as %d", count)
        }
    }

    private func row(_ lane: AccountLane) -> some View {
        let isOn = !left.contains(lane.id), tone = appModel.tone(lane.id, ok), shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button { left.formSymmetricDifference([lane.id]) } label: {
            HStack(spacing: zoom(14)) {
                MarkView(mark: lane.mark, size: 25, color: tone.mark).opacity(isOn ? 1 : 0.5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(lane.name).font(OkFont.text(14.5, 570))
                    Text(Self.place(lane.kind)).font(OkFont.text(13)).foregroundStyle(ok.ink2)
                }
                Spacer(minLength: 0)
                CheckMark(isOn: isOn, size: 19)
            }
            .padding(.horizontal, zoom(18))
            .frame(height: zoom(62))
            .background { shape.fill(ok.raise).overlay { if isOn { shape.fill(tone.strong.opacity(0.13)) } } }
            .overlay { shape.strokeBorder(isOn ? tone.strong.opacity(0.6) : ok.grid, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Onde ela foi achada.
    private static func place(_ kind: AccountKind?) -> String {
        switch kind {
        case .cursor: return L("no app Cursor")
        case .grokbot: return L("usa o login do Cursor")
        case .copilot: return L("no GitHub CLI")
        case .antigravity: return L("no app Antigravity")
        case .devin: return L("no Devin CLI")
        case .claude: return L("no Claude Code")
        case .opencode: return L("no OpenCode")
        default: return ""
        }
    }
}

extension AppModel {
    /// Fecha a primeira vez: as que ficaram de fora saem do menu, e as duas primeiras vão para a ilha.
    func finishWelcome(leaving left: Set<String>) {
        for id in left { setShown(id, false) }
        let first = shownLanes().filter { $0.main != nil }.prefix(2).map(\.id)
        if !first.isEmpty { display.island.picks = Array(first) }
        isWelcoming = false
    }
}
