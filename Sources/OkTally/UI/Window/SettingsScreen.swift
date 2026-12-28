import SwiftUI

/// Avisos, aparência e o que é do próprio app.
struct SettingsScreen: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var router: WindowRouter
    let moment: Moment

    @Environment(\.zoom) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(14)) {
            ScreenTitle(title).padding(.horizontal, zoom(10))
            GeometryReader { proxy in
                // Numa janela estreita a prévia dos avisos sai primeiro, antes de espremer as colunas.
                let showsPreview = proxy.size.width > zoom(1120)
                HStack(alignment: .top, spacing: zoom(34)) {
                    ScrollView(showsIndicators: false) {
                        HStack(alignment: .top, spacing: zoom(54)) {
                            AlertsColumn(appModel: appModel, alerts: appModel.alerts).frame(maxWidth: .infinity)
                            LookColumn(appModel: appModel, router: router, moment: moment).frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal, zoom(10))
                        .padding(.bottom, zoom(10))
                    }
                    if showsPreview { NoticePreview(appModel: appModel, alerts: appModel.alerts, moment: moment).frame(width: min(zoom(400), proxy.size.width * 0.29)) }
                }
            }
        }
        .padding(.top, zoom(10))
        .padding(.horizontal, zoom(22))
        .padding(.bottom, zoom(22))
    }

    private var title: String {
        let count = appModel.alerts.isOn.count
        switch count {
        case 0: return L("Nenhum aviso ligado.")
        case 1: return L("Um aviso ligado.")
        case AlertKind.allCases.count: return L("Todos os avisos ligados.")
        default: return LF("%d avisos ligados.", count)
        }
    }
}

// MARK: - Avisos

private struct AlertsColumn: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var alerts: AlertSettings

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        VStack(spacing: 0) {
            row(.pace, L("Quando uma cota não for chegar até a renovação"), L("Uma vez por cota, com a hora em que acaba"))
            row(.low, L("Quando restar pouco"), L("Arraste os dois cortes"), below: { CutSlider(alerts: alerts).padding(.top, zoom(14)).opacity(alerts.isOn.contains(.low) ? 1 : 0.5) })
            row(.back, L("Quando uma cota voltar"), L("Bom para quem está esperando a sessão de 5 h"))
            row(.spare, L("Quando for sobrar cota sem uso"), L("12 horas antes de renovar"))
            row(.balance, LF("Quando um saldo ficar abaixo de %@", MoneyText.short(Decimal(alerts.lowBalance))), balanceNote, trailing: {
                HStack(spacing: zoom(4)) {
                    OkButton(title: "–", height: 26, padding: 9) { alerts.lowBalance = Self.step(alerts.lowBalance, -1) }.disabled(alerts.lowBalance <= 1).accessibilityLabel(L("Diminuir"))
                    OkButton(title: "+", height: 26, padding: 9) { alerts.lowBalance = Self.step(alerts.lowBalance, 1) }.accessibilityLabel(L("Aumentar"))
                }
            })
            row(.signedOut, L("Quando um login cair"), L("Com o botão para entrar de novo"))
        }
    }

    /// De um em um até dez, de cinco em cinco depois.
    private static func step(_ value: Double, _ direction: Double) -> Double {
        let size = direction > 0 ? (value < 10 ? 1.0 : 5) : (value <= 10 ? 1 : 5)
        return max(1, value.rounded() + direction * size)
    }

    private var balanceNote: String {
        let names = appModel.lanes().filter(\.isBalanceOnly).map(\.name)
        return names.isEmpty ? L("OpenRouter, DeepSeek e Moonshot") : AppLanguage.current.list(names)
    }

    private func row(_ kind: AlertKind, _ title: String, _ note: String, @ViewBuilder trailing: () -> some View = { EmptyView() },
                     @ViewBuilder below: () -> some View = { EmptyView() }) -> some View {
        let isOn = alerts.isOn.contains(kind)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: zoom(18)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(OkFont.text(14, 560)).fixedSize(horizontal: false, vertical: true)
                    Text(note).font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
                }
                .opacity(isOn ? 1 : 0.62)
                Spacer(minLength: 0)
                trailing().opacity(isOn ? 1 : 0.5)
                OkSwitch(label: title, isOn: isOn) { alerts.toggle(kind) }
            }
            below()
        }
        .padding(.vertical, zoom(12))
        .overlay(alignment: .bottom) { Rule() }
    }
}

/// Os dois cortes numa barra só: vermelho é o último aviso, riscado é o primeiro.
private struct CutSlider: View {
    private enum Cut { case first, last }

    @ObservedObject var alerts: AlertSettings

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var held: Cut?

    var body: some View {
        VStack(spacing: zoom(4)) {
            GeometryReader { proxy in
                let unit = proxy.size.width / 100, first = CGFloat(alerts.cuts.first) * unit, last = CGFloat(alerts.cuts.last) * unit
                ZStack(alignment: .leading) {
                    ZStack(alignment: .leading) {
                        LinearGradient(colors: [ok.track, ok.ink.opacity(0.24)], startPoint: .leading, endPoint: .trailing)
                        Hatch(spacing: 6).background(ok.bg).frame(width: max(0, first - last)).offset(x: last)
                        ok.alarmColor.frame(width: last)
                    }
                    .frame(height: zoom(20))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    handle(last, L("Segundo aviso"), alerts.cuts.last) { alerts.setLastCut(alerts.cuts.last + $0) }
                    handle(first, L("Primeiro aviso"), alerts.cuts.first) { alerts.setFirstCut(alerts.cuts.first + $0) }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    if held == nil { held = abs(drag.startLocation.x - last) < abs(drag.startLocation.x - first) ? .last : .first }
                    let value = Int((drag.location.x / unit).rounded())
                    if held == .last { alerts.setLastCut(value) } else { alerts.setFirstCut(value) }
                }.onEnded { _ in held = nil })
            }
            .frame(height: zoom(30))
            GeometryReader { proxy in
                let unit = proxy.size.width / 100, close = alerts.cuts.last < 7
                label("0", 1, .leading, isStrong: false).opacity(close ? 0 : 1)
                label("\(alerts.cuts.last)%", CGFloat(alerts.cuts.last) * unit, .center)
                label("\(alerts.cuts.first)%", CGFloat(alerts.cuts.first) * unit, .center)
                label(L("100% cheia"), proxy.size.width, .trailing, isStrong: false).opacity(alerts.cuts.first > 72 ? 0 : 1)
            }
            .frame(height: zoom(18))
            .accessibilityHidden(true)
        }
    }

    private func handle(_ x: CGFloat, _ label: String, _ value: Int, _ change: @escaping (Int) -> Void) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(ok.solid)
            .frame(width: zoom(9), height: zoom(30))
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(ok.bg).padding(zoom(-2)))
            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            .offset(x: x - zoom(9) / 2)
            .pointerStyle(.frameResize(position: .trailing))
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue("\(value)%")
            .accessibilityAdjustableAction { change($0 == .increment ? 1 : -1) }
    }

    private func label(_ text: String, _ x: CGFloat, _ anchor: HorizontalAlignment, isStrong: Bool = true) -> some View {
        Text(text).font(OkFont.text(12.5, isStrong ? 570 : 400)).foregroundStyle(isStrong ? ok.ink : ok.ink3).fixedSize()
            .alignmentGuide(.leading) { d in (anchor == .leading ? 0 : anchor == .center ? d.width / 2 : d.width) - x }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Aparência e sistema

/// O que se ajusta à esquerda, o controle à direita (ou embaixo, quando não cabe).
private struct SettingRow<Control: View, Extra: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let control: Control
    @ViewBuilder let extra: Extra

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(10)) {
            Group {
                if let note {
                    HStack(spacing: zoom(18)) {
                        VStack(alignment: .leading, spacing: 1) {
                            name
                            Text(note).font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        control.fixedSize()
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: zoom(18)) {
                            name
                            Spacer(minLength: 0)
                            control.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: zoom(10)) {
                            name
                            control
                        }
                    }
                }
            }
            .frame(minHeight: zoom(36))
            extra
        }
        .padding(.vertical, zoom(10))
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rule() }
    }

    private var name: some View { Text(title).font(OkFont.text(14, 560)).lineLimit(1).fixedSize() }
}

extension SettingRow where Extra == EmptyView {
    init(title: String, note: String? = nil, @ViewBuilder control: () -> Control) { self.init(title: title, note: note, control: control, extra: { EmptyView() }) }
}

private struct LookColumn: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var router: WindowRouter
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let display = appModel.display
        VStack(spacing: 0) {
            SettingRow(title: L("Tema")) {
                OkSegmented(label: L("Tema"), options: [.init(Display.Theme.automatic, L("Igual ao Mac")), .init(.dark, L("Escuro")), .init(.light, L("Claro"))],
                            selection: display.theme, height: 26, padding: 12, size: 13, radius: 9) { display.theme = $0 }
            }
            TextSizeRow(display: display)
            SettingRow(title: L("A cor das barras mostra")) {
                OkSegmented(label: L("A cor das barras mostra"), options: [.init(Display.ColorsBy.account, L("De quem é")), .init(.left, L("Quanto resta"))],
                            selection: display.colorsBy, height: 26, padding: 12, size: 13, radius: 9) { display.colorsBy = $0 }
            }
            if display.colorsBy == .account { accountColors } else { ScaleEditor(appModel: appModel) }
            SettingRow(title: L("Ordem das contas")) { EmptyView() } extra: {
                FlowRow(spacing: zoom(8), lineSpacing: zoom(8)) {
                    SortTabs(appModel: appModel, isNamed: false)
                    UndoButton(appModel: appModel, height: 28)
                }
                .padding(.top, zoom(-4))
            }
            SettingRow(title: L("Ilha e barra de menu")) { OkButton(title: L("Escolher as contas"), icon: .island) { router.tab = .surfaces } }
            SettingRow(title: L("Idioma")) {
                OkSegmented(label: L("Idioma"), options: [.init("", L("Igual ao Mac"))] + AppLanguage.allCases.map { .init($0.rawValue, $0.ownName) },
                            selection: appModel.language?.rawValue ?? "", height: 26, padding: 12, size: 13, radius: 9) { appModel.language = AppLanguage(rawValue: $0) }
            }
            if let loginItem = appModel.loginItem { LoginItemRow(loginItem: loginItem) }
            if let skill = appModel.agentSkill { AgentSkillRow(skill: skill) }
            if let updates = appModel.updates { UpdateRows(updates: updates, moment: moment) } else {
                SettingRow(title: LF("Versão %@", appModel.currentVersion)) { Text(L("Esta cópia não se atualiza")).font(OkFont.text(13.5)).foregroundStyle(ok.ink2) }
            }
            HStack {
                Spacer()
                OkButton(title: L("Sair do OkTally")) { NSApp.terminate(nil) }
            }
            .padding(.top, zoom(14))
        }
    }

    private var accountColors: some View {
        let ids = appModel.lanes(now: moment.now).map(\.id).filter(appModel.isShown), isCustom = !appModel.display.paints.isEmpty
        return VStack(alignment: .leading, spacing: zoom(8)) {
            HStack {
                Text(L("Cor de cada conta")).font(OkFont.text(14, 560))
                Spacer()
                if isCustom { OkButton(title: L("Voltar ao padrão"), height: 28, padding: 11, size: 12.5) { appModel.display.paints = [:] } }
            }
            .frame(minHeight: zoom(30))
            FlowRow(spacing: zoom(16), lineSpacing: zoom(11)) {
                ForEach(ids, id: \.self) { id in
                    ColorDot(color: appModel.tone(id, ok).strong, label: appModel.accountName(id)) {
                        ColorPick.shared.open(appModel.accountTone(id, dark: true).strong) { appModel.display.paints[id] = .custom($0) }
                    }
                }
            }
        }
        .padding(.top, zoom(12))
        .padding(.bottom, zoom(14))
        .overlay(alignment: .bottom) { Rule() }
    }
}

/// O tamanho de tudo, na tela em que esta janela está.
struct TextSizeRow: View {
    @ObservedObject var display: Display

    @Environment(\.screenKind) private var screen

    var body: some View {
        SettingRow(title: L("Tamanho do texto"), note: note) {
            OkSegmented(label: L("Tamanho do texto"), options: zip(TextSize.allCases, [11, 13, 15, 18]).map { .init($0, "A", size: $1, spoken: $0.name) },
                        selection: display.textSize(on: screen), height: 26, padding: 12, size: 15, radius: 9) { display.setTextSize($0, on: screen) }
        }
    }

    /// Um Mac sem tela própria só tem monitores, e não há o que separar.
    private var note: String? {
        guard ScreenKind.macHasScreen else { return nil }
        return screen == .mac ? L("Vale para a tela do Mac. O monitor tem o dele.") : L("Vale para o monitor. A tela do Mac tem o dela.")
    }
}

/// A escala inteira, ao vivo. Arraste um ponto para mudar onde a cor vale; clique para trocar a cor.
private struct ScaleEditor: View {
    @ObservedObject var appModel: AppModel

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var held: UUID?

    var body: some View {
        let scale = appModel.usageColorScale
        VStack(alignment: .leading, spacing: zoom(10)) {
            HStack(spacing: zoom(8)) {
                Text(L("Cor em cada nível")).font(OkFont.text(14, 560))
                Spacer()
                if scale != .standard { OkButton(title: L("Voltar ao padrão"), height: 28, padding: 11, size: 12.5) { appModel.usageColorScale = .standard } }
                OkButton(title: L("Novo ponto"), icon: .plus, height: 28, padding: 11, size: 12.5) { appModel.usageColorScale = scale.addingStop() }
            }
            .frame(minHeight: zoom(30))
            GeometryReader { proxy in
                let unit = proxy.size.width / 100
                ZStack(alignment: .leading) {
                    LinearGradient(stops: stride(from: 0.0, through: 100, by: 2).map { .init(color: Color(usage: scale.color(atPercent: $0)), location: $0 / 100) }, startPoint: .leading, endPoint: .trailing)
                        .frame(height: zoom(12)).clipShape(Capsule()).padding(.top, zoom(5))
                        .frame(maxHeight: .infinity, alignment: .top)
                    ForEach(scale.stops) { stop in point(stop, unit, scale) }
                }
            }
            .frame(height: zoom(44))
            Text(L("Arraste um ponto para mudar o nível. Clique nele para trocar a cor, ou com o botão direito para tirá-lo."))
                .font(OkFont.text(12.5)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, zoom(12))
        .padding(.bottom, zoom(14))
        .overlay(alignment: .bottom) { Rule() }
    }

    private func point(_ stop: UsageColorStop, _ unit: CGFloat, _ scale: UsageColorScale) -> some View {
        let recolor = { ColorPick.shared.open(stop.color) { appModel.usageColorScale = appModel.usageColorScale.replacingColor(id: stop.id, color: $0) } }
        return VStack(spacing: zoom(4)) {
            Circle().fill(Color(usage: stop.color)).overlay(Circle().strokeBorder(ok.isDark ? .white : ok.ink, lineWidth: 2)).frame(width: zoom(22), height: zoom(22))
            Text(verbatim: "\(Int(stop.percent.rounded()))%").font(OkFont.text(12, held == stop.id ? 620 : 500)).fixedSize()
        }
        .frame(width: zoom(34))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged { drag in
            guard abs(drag.translation.width) >= 3 || held == stop.id else { return }
            if held == nil { start = stop.percent }
            held = stop.id
            appModel.usageColorScale = appModel.usageColorScale.replacingPercent(id: stop.id, percent: (start + drag.translation.width / unit).rounded())
        }.onEnded { _ in
            if held == nil { recolor() }
            held = nil
        })
        .contextMenu {
            Button(L("Trocar a cor…"), action: recolor)
            Button(L("Tirar este ponto")) { appModel.usageColorScale = scale.removing(id: stop.id) }.disabled(scale.stops.count <= UsageColorScale.minimumStops)
        }
        .offset(x: CGFloat(stop.percent) * unit - zoom(34) / 2)
        .zIndex(held == stop.id ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityAdjustableAction { direction in
            appModel.usageColorScale = scale.replacingPercent(id: stop.id, percent: stop.percent + (direction == .increment ? 1 : -1))
        }
    }

    /// Onde o ponto estava quando foi pego.
    @State private var start = 0.0
}

private struct LoginItemRow: View {
    @ObservedObject var loginItem: LoginItemController

    @Environment(\.ok) private var ok

    var body: some View {
        SettingRow(title: L("Abrir junto com o Mac"), note: L("Fechado, ele não guarda seu histórico nem avisa quando uma cota está acabando.")) {
            OkSwitch(label: L("Abrir junto com o Mac"), isOn: loginItem.state == .on) { loginItem.set(loginItem.state != .on) }
        } extra: {
            if loginItem.state == .needsApproval {
                Text(L("O macOS está bloqueando. Ligue o OkTally na lista de Itens de Início.")).font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
                OkButton(title: L("Abrir Ajustes do Sistema"), action: loginItem.openSystemSettings)
            }
            if let failure = loginItem.failure { Text(LF("O macOS recusou: %@", failure)).font(OkFont.text(13)).foregroundStyle(ok.bad).fixedSize(horizontal: false, vertical: true) }
        }
        .onAppear(perform: loginItem.refresh)
    }
}

private struct AgentSkillRow: View {
    @ObservedObject var skill: AgentSkill

    @Environment(\.ok) private var ok

    var body: some View {
        let names = AppLanguage.current.list(skill.found.map(\.name))
        SettingRow(title: L("Mostrar as cotas aos agentes"),
                   note: skill.found.isEmpty ? L("Nenhum agente encontrado neste Mac. Serve para o Claude Code e o Codex.") : skill.found.count == 1 ? LF("%@ passa a ver quanto resta em cada conta antes de escolher um modelo. Não precisa copiar nada.", names)
                       : LF("%@ passam a ver quanto resta em cada conta antes de escolher um modelo. Não precisa copiar nada.", names)) {
            OkSwitch(label: L("Mostrar as cotas aos agentes"), isOn: skill.isOn) { skill.set(!skill.isOn) }.disabled(skill.found.isEmpty && !skill.isOn)
        } extra: {
            if let failure = skill.failure { Text(failure).font(OkFont.text(13)).foregroundStyle(ok.bad).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

private struct UpdateRows: View {
    @ObservedObject var updates: UpdateController
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var showsNews = false

    var body: some View {
        SettingRow(title: L("Atualizar sozinho"), note: L("Baixa em segundo plano e reinicia quando nenhuma janela dele estiver aberta.")) {
            OkSwitch(label: L("Atualizar sozinho"), isOn: updates.automatic) { updates.automatic.toggle() }
        }
        SettingRow(title: LF("Versão %@", updates.currentVersion)) { status } extra: {
            if case .failed(let failure) = updates.phase { Text(failure.message).font(OkFont.text(13)).foregroundStyle(ok.bad).fixedSize(horizontal: false, vertical: true) }
            Button { showsNews.toggle() } label: {
                HStack(spacing: zoom(5)) {
                    Text(L("O que mudou"))
                    IconView(icon: showsNews ? .up : .down, size: 11, weight: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).font(OkFont.text(13)).foregroundStyle(ok.ink2).padding(.top, zoom(-10))
            if showsNews {
                VStack(alignment: .leading, spacing: zoom(6)) {
                    ForEach(WhatsNew.lines, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                }
                .font(OkFont.text(13)).foregroundStyle(ok.ink2)
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        HStack(spacing: zoom(10)) {
            switch updates.phase {
            case .idle:
                if let last = updates.lastCheck {
                    HStack(spacing: zoom(6)) {
                        IconView(icon: .check, size: 15, weight: 1.7)
                        Text(L("Em dia"))
                    }
                    .help(LF("Última verificação: %@", moment.past(last)))
                }
                check
            case .checking:
                ProgressView().controlSize(.small)
                Text(L("Procurando…"))
            case .available(let release): OkButton(title: LF("Atualizar para a %@", release.version), solid: true, action: updates.installNow)
            case .downloading(let release, let progress):
                Text(release.map { LF("Baixando a %@", $0.version) } ?? L("Baixando…"))
                ProgressView(value: progress).frame(width: zoom(90))
            case .ready(let release): OkButton(title: LF("Instalar a %@ agora", release.version), solid: true, action: updates.installNow)
            case .installing: Text(L("Reiniciando…"))
            case .failed: check
            }
        }
        .font(OkFont.text(13.5))
        .foregroundStyle(ok.ink2)
    }

    private var check: some View { OkButton(title: L("Verificar agora"), action: updates.checkNow) }
}

// MARK: - É assim que chega

/// Os avisos ligados, com as contas da pessoa e números de exemplo.
private struct NoticePreview: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var alerts: AlertSettings
    let moment: Moment

    @Environment(\.zoom) private var zoom

    var body: some View {
        let notices = samples
        VStack(alignment: .leading, spacing: zoom(9)) {
            Text(L("É assim que chega")).okTitle(15.5).padding(.horizontal, zoom(4)).padding(.bottom, zoom(5)).accessibilityAddTraits(.isHeader)
            ForEach(notices, id: \.kind) { notice in NoticeCardView(appModel: appModel, notice: notice).transition(.opacity.combined(with: .move(edge: .top))) }
            if notices.isEmpty {
                Text(L("Com tudo desligado, você só descobre abrindo o menu.")).font(OkFont.text(14)).padding(zoom(6)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(OkInk.dark.ink)
        .padding(.horizontal, zoom(16))
        .padding(.vertical, zoom(18))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Wallpaper(window: CGRect(x: 300, y: 330, width: 420, height: 780)))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.2), value: alerts.isOn)
    }

    private var samples: [Notice] {
        let writer = NoticeWriter(moment: moment), lanes = appModel.shownLanes(now: moment.now).filter { $0.main != nil }
        guard let first = lanes.first else { return [] }
        func lane(_ index: Int) -> AccountLane { lanes[index % lanes.count] }
        func label(_ lane: AccountLane) -> String { (lane.long ?? lane.main)?.label ?? "weekly" }
        let short = lanes.first { $0.short != nil }, worst = lanes.first(where: \.runsOut) ?? first
        let end = worst.main?.course.endsAt.map(moment.date) ?? moment.date(40), renews = worst.main?.course.reset.map(moment.date) ?? moment.date(81)
        let roomy = lanes.filter { $0.id != worst.id && $0.isReliable && ($0.main?.course.spare ?? 0) > 20 }.prefix(1).map(\.name)
        return AlertKind.allCases.filter(alerts.isOn.contains).map { kind in
            switch kind {
            case .pace: return writer.runsOut(worst.id, name: worst.name, window: label(worst), endsAt: end, renewsAt: max(renews, end.addingTimeInterval(3600)), spare: Array(roomy))
            case .low:
                let who = short ?? lane(1)
                return writer.low(who.id, name: who.name, window: who.short?.label ?? label(who), left: alerts.cuts.last, renewsAt: moment.date(who.short?.course.reset ?? 41))
            case .back:
                let who = short ?? first
                return writer.back(who.id, name: who.name, window: who.short?.label ?? label(who))
            case .spare: return writer.spare(lane(1).id, name: lane(1).name, window: label(lane(1)), percent: 38, renewsAt: moment.date(12))
            case .balance:
                let who = appModel.lanes(now: moment.now).first(where: \.isBalanceOnly)
                return writer.lowBalance(who?.id ?? AccountKind.openrouter.rawValue, name: who?.name ?? AccountKind.openrouter.shortName, window: nil,
                                         amount: Decimal(alerts.lowBalance) - Decimal(string: "0.8")!, limit: Decimal(alerts.lowBalance))
            case .signedOut:
                // O login do GrokBot é o do Cursor, e é dele o aviso.
                let own = lanes.filter { $0.kind != .grokbot }, who = own.isEmpty ? first : own[3 % own.count]
                return writer.signedOut(who.id, name: who.name, lastGood: moment.now.addingTimeInterval(-20 * 3600))
            }
        }
    }
}

private struct NoticeCardView: View {
    @ObservedObject var appModel: AppModel
    let notice: Notice

    @Environment(\.zoom) private var zoom

    private var ok: OkInk { .dark }

    var body: some View {
        HStack(spacing: zoom(13)) {
            MarkView(mark: AccountID.kind(of: notice.accountId).map(ProviderMark.init(kind:)) ?? .attention, size: 24, color: appModel.tone(notice.accountId, ok).mark)
                .opacity(notice.kind == .signedOut ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(notice.title).font(OkFont.text(13, 590)).fixedSize(horizontal: false, vertical: true)
                Text(notice.body).font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, zoom(14))
        .padding(.vertical, zoom(11))
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(hex: 0x22252A).opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
