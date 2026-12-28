import SwiftUI

/// Todas as cotas na mesma régua de tempo.
struct HorizonScreen: View {
    enum Range: Int, CaseIterable {
        case three = 3, seven = 7, thirty = 30

        var title: String { LF("%d dias", rawValue) }

        func domain(_ moment: Moment) -> ChartDomain {
            let midnight = moment.calendar.startOfDay(for: moment.now).timeIntervalSince(moment.now) / 3600
            switch self {
            case .three: return ChartDomain(from: midnight, to: midnight + 96)
            case .seven: return ChartDomain(from: midnight - 24, to: midnight + 168)
            case .thirty: return ChartDomain(from: midnight - 48, to: midnight + 720)
            }
        }
    }

    private static let rowHeight: CGFloat = 76
    private static let nameWidth: CGFloat = 248
    private static let edge: CGFloat = 6

    @ObservedObject var appModel: AppModel
    @ObservedObject var router: WindowRouter
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var range = Range.seven
    @State private var time = 0.0
    @State private var isDragging = false
    @State private var orderBefore: ([String], AccountSort)?

    var body: some View {
        // Só saldo não tem régua de tempo.
        let lanes = appModel.shownLanes(now: moment.now).filter { $0.main != nil || $0.state != .fine }.map(\.onHorizon)
        let selected = lanes.first { $0.id == router.account } ?? lanes.first { $0.runsOut } ?? lanes.first
        VStack(alignment: .leading, spacing: zoom(12)) {
            VStack(alignment: .leading, spacing: zoom(12)) {
                ScreenTitle(Sentences(moment).headline(lanes, at: time))
                HorizonControls(appModel: appModel, range: $range, time: $time)
            }
            .padding(.horizontal, zoom(10))
            HStack(alignment: .top, spacing: zoom(22)) {
                ScrollView(showsIndicators: false) { rows(lanes, selected?.id) }
                if let selected { HorizonPanel(appModel: appModel, router: router, lane: selected, moment: moment).padding(.top, zoom(6)) }
            }
        }
        .padding(.top, zoom(10))
        .padding(.horizontal, zoom(22))
        .padding(.bottom, zoom(22))
    }

    private func rows(_ lanes: [AccountLane], _ selected: String?) -> some View {
        let domain = range.domain(moment)
        return VStack(spacing: 0) {
            GeometryReader { proxy in
                let ticks = range == .thirty ? domain.dates(moment) : domain.days(moment, long: proxy.size.width > zoom(640))
                TimeStrip(domain: domain, ticks: ticks, moment: moment, time: time, isSession: false, height: 24, size: 12.5)
                    .scrubs($time, domain, width: proxy.size.width, step: 1)
            }
            .frame(height: zoom(40))
            // Onde os gráficos de baixo começam.
            .padding(.leading, zoom(Self.edge) + zoom(Self.nameWidth))
            .padding(.trailing, zoom(10))
            Reorderable(items: lanes, axis: .vertical, step: zoom(Self.rowHeight), move: { appModel.arrange($0) }) { holding in
                isDragging = holding
                AccountMover(appModel: appModel).hold(holding, before: $orderBefore)
            } row: { lane, isHeld in
                row(lane, domain, isSelected: lane.id == selected, isHeld: isHeld)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ lane: AccountLane, _ domain: ChartDomain, isSelected: Bool, isHeld: Bool) -> some View {
        let quota = lane.main, course = quota?.course, tone = appModel.tone(lane.id, left: course?.at(time).left, ok), status = Sentences(moment).status(lane)
        let empty = lane.isReliable && ((course?.at(time).left ?? 100) < 0.5 || course?.lasts(from: time)?.runsOut == true)
        return HStack(spacing: 0) {
            HStack(spacing: zoom(10)) {
                Grip(height: 14).opacity(isSelected ? 0.95 : 0.4)
                MarkView(mark: lane.mark, size: 20, color: tone.mark).opacity(lane.isReliable ? 1 : 0.5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(lane.name).font(OkFont.text(14, 570)).inOneLine()
                    Text(status.text).font(OkFont.text(12.5)).foregroundStyle(status.isAlarm ? ok.bad : ok.ink2).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(verbatim: lane.isReliable || quota?.isAssumed == true ? "\(Int((course?.at(time).left ?? 0).rounded()))" : "?")
                    .okNumber(23).foregroundStyle(empty ? ok.bad : ok.ink)
            }
            .padding(.leading, zoom(4))
            .padding(.trailing, zoom(16))
            .frame(width: zoom(Self.nameWidth))
            Group {
                if let quota {
                    QuotaChart(quota: quota, tone: tone, domain: domain, ticks: range == .thirty ? domain.dates(moment) : domain.days(moment),
                               moment: moment, time: time, style: .row, showsForecast: lane.isReliable)
                } else {
                    Color.clear
                }
            }
            .frame(height: zoom(58))
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ok.rail))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(ok.grid, lineWidth: 1))
        }
        .padding(.leading, zoom(Self.edge))
        .padding(.trailing, zoom(10))
        .frame(height: zoom(Self.rowHeight) - 2)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(isHeld ? ok.raise2 : isSelected ? ok.raise : ok.bg))
        .contentShape(Rectangle())
        .onTapGesture { router.account = lane.id }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Sentences(moment).about(lane))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Em que ordem, e quantos dias.
struct HorizonControls: View {
    @ObservedObject var appModel: AppModel
    @Binding var range: HorizonScreen.Range
    @Binding var time: Double

    @Environment(\.zoom) private var zoom

    var body: some View {
        HStack(spacing: zoom(8)) {
            // Escolhe primeiro: o que vem depois não encolhe.
            SortTabs(appModel: appModel, isLarge: true).layoutPriority(1)
            UndoButton(appModel: appModel, height: 28, size: 13)
            if time > 0 { OkButton(title: L("Voltar para agora"), solid: true, height: 28) { time = 0 } }
            Spacer()
            OkSegmented(label: L("Período"), options: HorizonScreen.Range.allCases.map { .init($0, $0.title) }, selection: range, height: 26, padding: 12, size: 13, radius: 9) {
                range = $0
                time = 0
            }
        }
        .animation(.easeOut(duration: 0.2), value: appModel.orderToRestore == nil)
    }
}

/// A conta escolhida, em números: quanto se gasta, quanto dá para gastar e o que acontece.
struct HorizonPanel: View {
    static let width: CGFloat = 320

    @ObservedObject var appModel: AppModel
    @ObservedObject var router: WindowRouter
    let lane: AccountLane
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    private var quota: Quota? { lane.main }

    var body: some View {
        let tone = appModel.tone(lane.id, left: quota?.course.left, ok)
        SidePanel(width: Self.width) {
            FillingScroll {
                VStack(alignment: .leading, spacing: zoom(18)) {
                    header(tone)
                    if let quota, lane.isReliable {
                        gauge(quota.course, tone)
                        if let pace = quota.course.pace, let safe = quota.course.safePace { paces(pace, safe, tone) }
                    } else {
                        Text(Sentences(moment).about(lane)).font(OkFont.text(13.5)).foregroundStyle(ok.ink2)
                    }
                    facts
                    HorizonActions(appModel: appModel, id: lane.id)
                    Spacer(minLength: 0)
                    HStack(spacing: zoom(4)) {
                        Text(AccountConnection.sentence(lane))
                        Button(L("Ver a conta")) { router.open(lane.id) }
                        .buttonStyle(.plain).underline().foregroundStyle(ok.ink2)
                    }
                    .font(OkFont.text(12.5)).foregroundStyle(ok.ink3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func header(_ tone: ToneInk) -> some View {
        HStack(spacing: zoom(12)) {
            MarkView(mark: lane.mark, size: 28, color: tone.mark)
            VStack(alignment: .leading, spacing: zoom(2)) {
                Text(lane.name).okTitle(19).inOneLine()
                Text([lane.plan.map { LF("Plano %@", $0) }, quota.map(\.phrase)].compactMap { $0 }.joined(separator: ", "))
                    .font(OkFont.text(13)).foregroundStyle(ok.ink2).lineLimit(1)
            }
        }
    }

    private func gauge(_ course: QuotaCourse, _ tone: ToneInk) -> some View {
        let height = zoom(212), point = course.at(0), short = course.endsAt != nil, spare = course.spare
        // Dois rótulos ao lado da coluna: onde está agora, e o que sobra ou falta.
        var now = height * (1 - point.left / 100)
        var then = short ? height * (1 - (point.left + min(100, point.left + point.miss)) / 200) : spare >= 5 ? height * (1 - spare / 200) : height - zoom(26)
        let apart = zoom(76)
        if course.pace != nil, abs(now - then) < apart {
            if then < now {
                let middle = (now + then) / 2
                now = middle + apart / 2
                then = middle - apart / 2
            } else {
                then = now + apart
            }
        }
        let end = zoom(24), over = max(now, then) - (height - end), under = end - min(now, then), shift = over > 0 ? -over : under > 0 ? under : 0
        let renews = course.reset.map { moment.day(moment.date($0)) } ?? ""
        return HStack(spacing: zoom(20)) {
            GaugeColumn(reading: GaugeReading(point), tone: tone, width: zoom(34), height: height, radius: 7, hatch: 6)
            ZStack(alignment: .topLeading) {
                Color.clear
                call(NumberText.fixed(point.left, digits: 0) + "%", L("agora"), 42, ok.ink).position(y: now + shift)
                if course.pace != nil {
                    if short {
                        call(LF("faltam %d%%", Int((need(course) - point.left).rounded())), LF("para chegar até %@", renews), 24, ok.bad).position(y: then + shift)
                    } else if spare >= 5 {
                        call(LF("sobram %d%%", Int(spare.rounded())), LF("quando renovar, %@", renews), 24, ok.ink).position(y: then + shift)
                    } else {
                        call(L("chega justo"), LF("quando renovar, %@", renews), 24, ok.ink).position(y: then + shift)
                    }
                }
            }
            .frame(height: height)
        }
    }

    private func need(_ course: QuotaCourse) -> Double { min(100, (course.pace ?? 0) * (course.reset ?? 0) / 24) }

    private func call(_ big: String, _ small: String, _ size: CGFloat, _ color: Color) -> some View {
        let width = zoom(220)
        return VStack(alignment: .leading, spacing: zoom(3)) {
            Text(big).okNumber(size).foregroundStyle(color).fixedSize()
            Text(small).font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize()
        }
        .frame(width: width, alignment: .leading)
        .offset(x: width / 2)
    }

    private func paces(_ pace: Double, _ safe: Double, _ tone: ToneInk) -> some View {
        let top = max(pace, safe, 0.01)
        return VStack(spacing: zoom(13)) {
            paceRow(L("Você gasta"), pace, parts: [(tone.strong, min(pace, safe) / top), (ok.alarmColor, max(0, pace - safe) / top)])
            paceRow(L("Dá para gastar"), safe, parts: [(ok.ink2, safe / top)])
        }
    }

    private func paceRow(_ label: String, _ value: Double, parts: [(Color, Double)]) -> some View {
        VStack(spacing: zoom(8)) {
            HStack {
                Text(label).foregroundStyle(ok.ink2)
                Spacer()
                Text(LF("%@ por dia", NumberText.percent(value))).font(OkFont.text(13.5, 570))
            }
            .font(OkFont.text(13.5))
            GeometryReader { proxy in
                HStack(spacing: 0) { ForEach(parts.indices, id: \.self) { parts[$0].0.frame(width: proxy.size.width * parts[$0].1) } }
            }
            .frame(height: zoom(5))
            .background(ok.track)
            .clipShape(Capsule())
        }
    }

    private var facts: some View {
        VStack(spacing: 0) {
            ForEach(Array(factList.enumerated()), id: \.offset) { _, fact in
                Rule()
                HStack(alignment: .firstTextBaseline) {
                    Text(fact.label).foregroundStyle(ok.ink2)
                    Spacer(minLength: zoom(12))
                    Text(fact.value).font(OkFont.text(13.5, 570)).foregroundStyle(fact.isAlarm ? ok.bad : ok.ink).multilineTextAlignment(.trailing)
                }
                .font(OkFont.text(13.5))
                .padding(.vertical, zoom(8))
            }
        }
    }

    private struct Fact { let label: String, value: String, isAlarm: Bool }

    private var factList: [Fact] {
        var list: [Fact] = []
        func add(_ label: String, _ value: String, _ alarm: Bool = false) { list.append(Fact(label: label, value: value, isAlarm: alarm)) }
        if case .stale(let since) = lane.state { add(L("Última leitura"), moment.ago(since)) }
        if let course = quota?.course, lane.isReliable {
            if let end = course.endsAt { add(L("Acaba"), end <= 0 ? L("acabou") : moment.when(moment.date(end)), true) }
            if let reset = course.reset {
                let date = moment.date(reset)
                add(L("Renova"), moment.isFar(date) ? "\(moment.calendarDay(date)), \(moment.clock(date))" : moment.when(date))
            }
            if course.endsAt != nil {
                add(L("Fica sem"), moment.duration(course.gap), true)
            } else if let pace = course.pace, pace > 0.05 {
                let hours = course.left / pace * 24
                if hours < 24 * 365 { add(L("Se não renovasse"), LF("iria até %@", moment.calendarDay(moment.date(hours)))) }
            }
        }
        for other in lane.quotas where other.label != quota?.label {
            let left = "\(Int(other.course.left.rounded()))%"
            let renews = other.course.reset.map { LF("renova %@", moment.brief(moment.date($0))) }
            add(other.span == .session && lane.quotas.filter { $0.span == .session }.count == 1 ? L("Sessão de 5 h") : other.title(among: lane.quotas),
                [left, renews].compactMap { $0 }.joined(separator: ", "), lane.isReliable && (other.course.left < 20 || other.course.endsAt != nil))
        }
        if let balance = lane.balance { add(L("Saldo"), balance) }
        return list
    }
}

/// O que se faz com a conta sem sair do Horizonte. Em inglês os dois nem sempre cabem lado a lado.
struct HorizonActions: View {
    @ObservedObject var appModel: AppModel
    let id: String

    @Environment(\.zoom) private var zoom

    var body: some View {
        let isOn = appModel.isOn(.island, id), full = appModel.display.island.isFull, warns = appModel.alerts.allows(.pace, id)
        FlowRow(spacing: zoom(8), lineSpacing: zoom(8)) {
            OkButton(title: isOn ? L("Tirar da ilha") : L("Pôr na ilha"), icon: .island, solid: true) { appModel.toggle(id, on: .island) }
                .disabled(full && !isOn)
                .help(full && !isOn ? L("Cabem quatro. Tire uma para pôr outra.") : "")
            OkButton(title: warns ? L("Avisando") : L("Avisar antes"), icon: warns ? .bell : .bellOff) { appModel.alerts.toggle(.pace, for: id) }
                .help(L("Avisa quando esta conta for acabar antes de renovar."))
        }
    }
}

/// De onde vem a leitura de cada conta, no meio de uma frase.
enum AccountConnection {
    /// "Conectada: lida do Devin CLI."
    static func sentence(_ lane: AccountLane) -> String { lane.needsLogin ? L("Sem login") + "." : LF("Conectada: %@.", text(lane.id)) }

    static func text(_ id: String) -> String {
        let isExtra = !AccountID.isLegacy(id)
        switch AccountID.kind(of: id) {
        case .cursor: return isExtra ? L("login no navegador") : L("lida do app Cursor")
        case .grokbot: return L("segue o Cursor")
        case .antigravity: return isExtra ? L("login no navegador") : L("lida do Antigravity")
        case .devin: return L("lida do Devin CLI")
        case .copilot: return L("lida do gh CLI")
        case .kiro: return L("importada do Kiro")
        case .opencode: return L("lida do OpenCode")
        case .mimo: return L("sessão web")
        case .claude, .codex, .supergrok, .kimi: return L("login no navegador")
        case let kind?: return kind.usesAPIKey ? L("chave de API") : L("login no navegador")
        case nil: return ""
        }
    }
}
