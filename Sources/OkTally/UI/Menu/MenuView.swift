import SwiftUI

/// Uma tela da janela. Tudo o que se configura mora numa delas.
enum WindowTab: String, CaseIterable, Identifiable {
    case horizon, usage, accounts, surfaces, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .horizon: return L("Horizonte")
        case .usage: return L("Consumo")
        case .accounts: return L("Contas")
        case .surfaces: return L("Ilha e barra")
        case .settings: return L("Ajustes")
        }
    }
}

/// O que o menu e a ilha pedem para o resto do app fazer.
@MainActor
struct AppActions {
    var openWindow: (WindowTab) -> Void = { _ in }
    /// Abrir a janela nesta conta, já entrando de novo.
    var signIn: (String) -> Void = { _ in }
    var addAccount: () -> Void = {}
    /// O Kiro deste Mac está em outra conta: trazê-la.
    var addKiro: () -> Void = {}

    /// As mesmas, para um menu: ele fecha antes, ou ficaria por cima da janela.
    func closing(_ close: @escaping () -> Void) -> AppActions {
        AppActions(openWindow: { close(); openWindow($0) }, signIn: { close(); signIn($0) }, addAccount: { close(); addAccount() }, addKiro: { close(); addKiro() })
    }
}

/// O menu: a conta escolhida em cima, com o gráfico dela, e uma coluna por conta embaixo.
struct MenuView: View {
    /// No tamanho de sempre.
    static let size = CGSize(width: 492, height: 680)
    fileprivate static let columnsHeight: CGFloat = 281

    @ObservedObject var appModel: AppModel
    /// Só para os renders: um instante fixo.
    var fixedNow: Date?
    private let given: AppActions
    /// Em que tela ele está. O da barra de menu não sabe, e olha onde o mouse clicou.
    private let screen: ScreenKind?

    @Environment(\.ok) private var ok
    @Environment(\.dismiss) private var dismiss
    @State private var clicked = ScreenKind.underMouse
    @State private var quotaLabel: String?
    @State private var time = 0.0
    @State private var isDragging = false
    @State private var orderBefore: ([String], AccountSort)?
    @State private var grown = false
    @State private var isRefreshing = false

    init(appModel: AppModel, actions: AppActions? = nil, screen: ScreenKind? = nil, fixedNow: Date? = nil) {
        self.appModel = appModel
        self.screen = screen
        self.fixedNow = fixedNow
        given = actions ?? AppActions()
    }

    private var actions: AppActions { given.closing { dismiss() } }
    private var zoom: Zoom { appModel.display.zoom(on: screen ?? clicked) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let now = fixedNow ?? timeline.date, lanes = appModel.shownLanes(now: now)
            VStack(spacing: 0) {
                if !appModel.isWelcoming { MenuNotices(appModel: appModel, addKiro: actions.addKiro) }
                content(lanes, Moment(now: now))
                    .frame(width: zoom(Self.size.width), height: zoom(Self.size.height))
            }
            .background(LinearGradient(colors: [ok.bg, ok.deep], startPoint: .top, endPoint: .bottom))
            .foregroundStyle(ok.ink)
        }
        .frame(width: zoom(Self.size.width))
        .zoomed(appModel, on: screen ?? clicked)
        .inAppLanguage(appModel)
        .onAppear { clicked = .underMouse }
        .task { await appModel.kiroSwitch?.check() }
        .onAppear { withAnimation(.timingCurve(0.2, 0.85, 0.25, 1, duration: 0.6)) { grown = true } }
        .onDisappear {
            grown = false
            time = 0
            quotaLabel = nil
        }
    }

    @ViewBuilder
    private func content(_ lanes: [AccountLane], _ moment: Moment) -> some View {
        if appModel.isWelcoming {
            MenuWelcome(appModel: appModel, actions: actions, moment: moment)
        } else if let selected = lanes.first(where: { $0.id == appModel.menuSelection }) ?? lanes.first {
            VStack(spacing: 0) {
                hero(selected, lanes, moment)
                columns(lanes, selected.id, moment)
                SortTabs(appModel: appModel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, zoom(18))
                    .padding(.top, zoom(10))
                Spacer(minLength: zoom(4))
                footer(moment)
            }
        } else {
            MenuEmpty(hasHidden: !appModel.lanes(now: moment.now).isEmpty, openAccounts: { appModel.lanes(now: moment.now).isEmpty ? actions.addAccount() : actions.openWindow(.accounts) })
        }
    }

    // MARK: - Conta escolhida

    @ViewBuilder
    private func hero(_ lane: AccountLane, _ lanes: [AccountLane], _ moment: Moment) -> some View {
        let tone = appModel.tone(lane.id, left: lane.main?.course.left, ok)
        Group {
            if case .signedOut(let since) = lane.state {
                SignedOutHero(lane: lane, since: since, others: lanes.count - 1, moment: moment, tone: tone,
                              signIn: { actions.signIn(lane.id) },
                              skip: { appModel.menuSelection = lanes.first { $0.isReliable }?.id })
            } else {
                MenuHero(lane: lane, quotaLabel: $quotaLabel, time: $time, moment: moment,
                         tone: { appModel.tone(lane.id, left: $0, ok) })
            }
        }
        .frame(height: zoom(312))
        .background {
            ZStack {
                ok.rail
                RadialGradient(colors: [tone.strong.opacity(ok.glow), tone.strong.opacity(0)], center: UnitPoint(x: 0.08, y: 0),
                               startRadius: 0, endRadius: zoom(390))
            }
        }
        .clipped()
        .overlay(alignment: .bottom) { Rule() }
        .animation(.easeOut(duration: 0.18), value: lane.id)
    }

    // MARK: - Colunas

    private func columns(_ lanes: [AccountLane], _ selected: String, _ moment: Moment) -> some View {
        let edge = zoom(22), width = zoom(Self.size.width) - 2 * edge, step = max(zoom(37), width / CGFloat(max(1, lanes.count))), mover = AccountMover(appModel: appModel)
        return ScrollView(step * CGFloat(lanes.count) > width + 1 ? .horizontal : [], showsIndicators: false) {
            Reorderable(items: lanes, axis: .horizontal, step: step, move: mover.move) { holding in
                isDragging = holding
                mover.hold(holding, before: $orderBefore)
            } row: { lane, isHeld in
                MenuColumn(lane: lane, moment: moment, time: time, tone: appModel.tone(lane.id, left: lane.main?.course.at(time).left, ok),
                           step: step, isSelected: lane.id == selected, grown: grown,
                           delay: Double(lanes.firstIndex { $0.id == lane.id } ?? 0) * 0.03)
                    .onHover { if $0, !isDragging { select(lane.id, was: selected) } }
                    .onTapGesture { select(lane.id, was: selected) }
                    .shadow(color: .black.opacity(isHeld ? 0.35 : 0), radius: 8, y: 2)
            }
        }
        .scrollDisabled(step * CGFloat(lanes.count) <= width + 1 || isDragging)
        .frame(width: width, height: zoom(Self.columnsHeight), alignment: .topLeading)
        .padding(.horizontal, edge)
    }

    private func select(_ id: String, was: String) {
        guard id != was else { return }
        // O relógio de uma sessão não serve para uma semana.
        if quotaLabel != nil { time = 0 }
        quotaLabel = nil
        appModel.menuSelection = id
    }

    // MARK: - Rodapé

    private func footer(_ moment: Moment) -> some View {
        HStack(spacing: zoom(2)) {
            OkIconButton(icon: .refresh, label: L("Atualizar agora"), spinning: isRefreshing) {
                guard !isRefreshing else { return }
                isRefreshing = true
                Task {
                    await appModel.refreshNow()
                    isRefreshing = false
                }
            }
            Text(appModel.lastReading.map(moment.ago) ?? "")
                .font(OkFont.text(12.5)).foregroundStyle(ok.ink3).fixedSize()
                .padding(.trailing, zoom(10))
            UndoButton(appModel: appModel)
            if let updates = appModel.updates { UpdateChip(updates: updates) }
            Spacer(minLength: 0)
            Button { actions.openWindow(.surfaces) } label: {
                HStack(spacing: zoom(7)) {
                    IconView(icon: .island, size: 16)
                    Text(WindowTab.surfaces.title).font(OkFont.text(12.5, 550)).fixedSize()
                }
            }
            .buttonStyle(QuietButtonStyle())
            OkIconButton(icon: .window, label: L("Abrir a janela")) { actions.openWindow(.horizon) }
        }
        .padding(.horizontal, zoom(16))
        .padding(.bottom, zoom(10))
        .animation(.easeOut(duration: 0.2), value: appModel.orderToRestore == nil)
    }
}

/// Texto que vira botão ao passar o mouse.
struct QuietButtonStyle: ButtonStyle {
    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hovering ? ok.ink : ok.ink2)
            .padding(.leading, zoom(8))
            .padding(.trailing, zoom(11))
            .frame(height: zoom(30))
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering ? ok.raise2 : .clear))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

// MARK: - A conta escolhida

struct MenuHero: View {
    let lane: AccountLane
    @Binding var quotaLabel: String?
    @Binding var time: Double
    let moment: Moment
    let tone: (Double?) -> ToneInk

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    private var quota: Quota? { lane.quota(quotaLabel) ?? lane.main }

    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 0)
            if let quota { chart(quota) } else { noChart }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: zoom(18)) {
            number
            VStack(alignment: .leading, spacing: zoom(6)) {
                HStack(spacing: zoom(8)) {
                    MarkView(mark: lane.mark, size: 20, color: tone(quota?.course.left).mark)
                    Text(lane.name).font(OkFont.text(16.5, 600)).tracking(-0.165 * zoom.factor).inOneLine()
                }
                .frame(height: zoom(22))
                quotas.frame(height: zoom(26), alignment: .leading)
            }
            Spacer(minLength: 0)
            if time > 0 {
                OkButton(title: L("Voltar para agora"), solid: true, height: 28, padding: 11, size: 12.5) { time = 0 }.padding(.top, zoom(14))
            }
        }
        .padding(.leading, zoom(24))
        .padding(.trailing, zoom(20))
        .padding(.top, zoom(21))
    }

    @ViewBuilder
    private var number: some View {
        if let quota {
            let point = quota.course.at(time), left = point.left.wholeLeft
            let alarmed = lane.isReliable && (left == 0 || quota.course.lasts(from: time)?.runsOut == true)
            HStack(alignment: .firstTextBaseline, spacing: zoom(2)) {
                Text(verbatim: (quota.isEstimated ? "~" : "") + "\(left)").okNumber(64).foregroundStyle(alarmed ? ok.bad : ok.ink)
                Text(verbatim: "%").font(OkFont.number(32)).foregroundStyle(ok.ink2)
            }
            .fixedSize()
            .frame(height: zoom(56))
            .contentTransition(.numericText(value: Double(left)))
        } else if let balance = lane.balance {
            Text(balance).okNumber(44).fixedSize().frame(height: zoom(56))
        }
    }

    @ViewBuilder
    private var quotas: some View {
        if lane.quotas.count > 1, let quota {
            QuotaTabs(lane: lane, selected: quota) { label in
                quotaLabel = label
                time = 0
            }
        } else {
            Text(subtitle).font(OkFont.text(13)).foregroundStyle(ok.ink2).lineLimit(1)
        }
    }

    private var subtitle: String {
        if case .stale(let since) = lane.state { return LF("lida %@", moment.ago(since)) }
        guard let quota else { return lane.isBalanceOnly ? L("saldo") : Sentences(moment).status(lane).text }
        switch quota.span {
        case .session: return L("sessão de 5 h")
        case .day: return L("cota do dia")
        case .week: return L("cota semanal")
        case .month: return L("cota mensal")
        }
    }

    private func chart(_ quota: Quota) -> some View {
        let domain = ChartDomain.menu(quota, moment), ticks = quota.span.isShort ? domain.hourTicks(moment) : domain.days(moment)
        return VStack(spacing: 0) {
            QuotaChart(quota: quota, tone: tone(quota.course.left), domain: domain, ticks: ticks, moment: moment, time: time, showsForecast: lane.isReliable)
                .frame(height: zoom(174))
            Rule()
            TimeStrip(domain: domain, ticks: ticks, moment: moment, time: time, isSession: quota.span.isShort).frame(height: zoom(34))
        }
        .scrubs($time, domain, width: zoom(MenuView.size.width), step: quota.span.isShort ? 0.25 : 1)
    }

    private var noChart: some View {
        Text(lane.isBalanceOnly ? L("Saldo não tem teto, então não tem gráfico.") : Sentences(moment).about(lane))
            .font(OkFont.text(13.5)).foregroundStyle(ok.ink2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, zoom(24))
            .padding(.top, zoom(26))
    }
}

/// Qual cota da conta está à vista. As duas principais ficam em abas; o resto, num menu.
struct QuotaTabs: View {
    let lane: AccountLane
    let selected: Quota
    let pick: (String) -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let first = [lane.long, lane.short].compactMap { $0 }, extra = lane.quotas.filter { q in !first.contains { $0.label == q.label } }
        let shown = first + extra.filter { extra.count == 1 || $0.label == selected.label }.prefix(1)
        let rest = lane.quotas.filter { q in !shown.contains { $0.label == q.label } }
        HStack(spacing: zoom(6)) {
            OkSegmented(label: L("Qual cota ver"), options: shown.map { quota in
                .init(quota.label, title(quota), alarm: quota.label != selected.label && lane.isReliable && quota.course.endsAt != nil)
            }, selection: selected.label, pick: pick)
            if !rest.isEmpty {
                Menu {
                    ForEach(rest) { quota in Button("\(quota.title): \(quota.course.left.wholeLeft)%") { pick(quota.label) } }
                } label: {
                    Text(verbatim: "+\(rest.count)").font(OkFont.text(12, 550))
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .foregroundStyle(ok.ink2)
                .fixedSize()
            }
        }
    }

    private func title(_ quota: Quota) -> String {
        let name = quota.title(among: lane.quotas)
        return quota.label == selected.label ? name : "\(name): \(quota.course.left.wholeLeft)%"
    }
}

/// O login caiu: o topo vira o recado, com o remédio ali mesmo.
struct SignedOutHero: View {
    let lane: AccountLane
    let since: Date?
    let others: Int
    let moment: Moment
    let tone: ToneInk
    let signIn: () -> Void
    let skip: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MarkView(mark: lane.mark, size: 42, color: tone.mark).opacity(0.5)
            Text(LF("%@ pediu login de novo.", lane.name)).okTitle(23).padding(.top, zoom(20))
            Text(message).font(OkFont.text(14)).foregroundStyle(ok.ink2).lineSpacing(zoom(3)).padding(.top, zoom(7))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: zoom(8)) {
                OkButton(title: L("Entrar de novo"), solid: true, height: 34, padding: 16, action: signIn)
                if others > 0 { OkButton(title: L("Agora não"), height: 34, padding: 15, action: skip) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, zoom(28))
        .padding(.top, zoom(30))
        .padding(.bottom, zoom(24))
    }

    private var message: String {
        var parts = [L("Tentei renovar sozinho e não deu.")]
        if let since { parts.append(NoticeWriter(moment: moment).lastGood(since)) }
        if others > 0 { parts.append(L("As outras contas seguem atualizando.")) }
        return parts.joined(separator: " ")
    }
}

// MARK: - Uma coluna

struct MenuColumn: View {
    let lane: AccountLane
    let moment: Moment
    let time: Double
    let tone: ToneInk
    let step: CGFloat
    let isSelected: Bool
    var grown = true
    var delay = 0.0

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let reading = reading, foot = foot
        VStack(spacing: 0) {
            Text(number).okNumber(step < zoom(38) ? 15 : 17, 580).foregroundStyle(foot.alarm ? ok.bad : isKnown ? ok.ink : ok.ink2)
                .lineLimit(1).fixedSize().frame(height: zoom(21))
            gauge(reading).padding(.top, zoom(9))
            MarkView(mark: lane.mark, size: 18, color: tone.mark).opacity(isKnown ? 1 : 0.6).padding(.top, zoom(11))
            Text(foot.first).font(OkFont.text(12, 570)).foregroundStyle(foot.alarm ? ok.bad : ok.ink).frame(height: zoom(15)).padding(.top, zoom(7))
            Text(foot.second).font(OkFont.text(11.5)).foregroundStyle(foot.alarm ? ok.bad : ok.ink2).frame(height: zoom(14))
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.top, zoom(15))
        .frame(width: step, height: zoom(MenuView.columnsHeight))
        .background { if isSelected { highlight } }
        .contentShape(Rectangle())
        .pointerStyle(.grabIdle)
        .help(LF("%@. Arraste para mudar a ordem.", lane.name))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Sentences(moment).about(lane))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var isKnown: Bool { lane.isReliable }

    private var number: String {
        if case .signedOut = lane.state { return "?" }
        guard let quota = lane.main else { return lane.balance == nil ? "…" : "$" }
        return "\(quota.course.at(time).left.wholeLeft)"
    }

    private var reading: GaugeReading {
        if case .signedOut = lane.state { return GaugeReading(.init(left: lane.main?.course.left ?? 0, keep: 0, miss: 0)) }
        return GaugeReading(lane.main?.course.at(time) ?? .init(left: 0, keep: 0, miss: 0))
    }

    @ViewBuilder
    private func gauge(_ reading: GaugeReading) -> some View {
        let height = zoom(148), width = min(zoom(22), step - zoom(14))
        if lane.main == nil, let balance = lane.balance {
            // Saldo: sem teto não há quanto encher.
            RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(ok.line, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(width: width, height: height)
                .overlay { Text(balance).font(OkFont.text(12, 580)).fixedSize().rotationEffect(.degrees(-90)) }
        } else {
            GaugeColumn(reading: reading, tone: tone, width: width, height: height)
                .opacity(isKnown ? 1 : 0.45)
                .mask(alignment: .bottom) { Rectangle().frame(height: grown ? height : 0).animation(.timingCurve(0.2, 0.85, 0.25, 1, duration: 0.6).delay(delay), value: grown) }
                .overlay(alignment: .top) {
                    if time == 0, lane.sessionRunsOut, let short = lane.short { SessionTag(title: short.title(among: lane.quotas)).offset(y: zoom(-8)) }
                }
        }
    }

    private var foot: (first: String, second: String, alarm: Bool) {
        if case .signedOut = lane.state { return (L("sem"), L("login"), true) }
        guard let quota = lane.main else { return (lane.balance == nil ? L("lendo…") : L("saldo"), "", false) }
        guard isKnown || quota.isAssumed, let lasts = quota.course.lasts(from: time) else { return ("—", "", false) }
        let when = moment.stacked(moment.date(lasts.until))
        return (when.0, when.1, lasts.runsOut || (isKnown && quota.course.at(time).left < 0.5))
    }

    private var highlight: some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 11, bottomTrailingRadius: 11, style: .continuous)
            .fill(LinearGradient(colors: [tone.strong.opacity(0.15), tone.strong.opacity(0.06)], startPoint: .top, endPoint: .bottom))
            .background(UnevenRoundedRectangle(bottomLeadingRadius: 11, bottomTrailingRadius: 11, style: .continuous).fill(ok.bg))
            .overlay(alignment: .bottom) { Grip(height: 13).rotationEffect(.degrees(90)).foregroundStyle(ok.ink3).padding(.bottom, zoom(5)) }
    }
}

/// "5 h" na borda da coluna: a sessão acaba antes de voltar.
struct SessionTag: View {
    let title: String
    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        Text(title).font(OkFont.text(10.5, 640)).foregroundStyle(ok.bad).fixedSize()
            .padding(.horizontal, zoom(4))
            .frame(height: zoom(15))
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(ok.bg))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(ok.alarmColor, lineWidth: 1))
    }
}

/// Nada para mostrar: ou não há conta ligada, ou todas estão escondidas.
struct MenuEmpty: View {
    let hasHidden: Bool
    let openAccounts: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(8)) {
            Text(hasHidden ? L("Todas as contas estão fora do menu.") : L("Nenhuma conta ligada ainda.")).okTitle(21)
            Text(hasHidden ? L("Escolha em Contas quais aparecem aqui.") : L("Entre no Claude, no Codex, no Cursor ou em outro, e o quanto resta aparece aqui."))
                .font(OkFont.text(13.5)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
            OkButton(title: hasHidden ? L("Escolher as contas") : L("Adicionar conta"), icon: hasHidden ? nil : .plus, solid: true, height: 36, padding: 18, action: openAccounts)
                .padding(.top, zoom(14))
        }
        .padding(zoom(28))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
