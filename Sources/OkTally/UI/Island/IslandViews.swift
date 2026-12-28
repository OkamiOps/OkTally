import SwiftUI

/// A ilha é preta nos dois temas: ela faz de conta que é a tela.
enum IslandInk {
    static let ok = OkInk.dark
    static let track = Color.white.opacity(0.13)
}

/// Um item da ilha ou da barra: logo, barra, número. A hora só aparece quando a pessoa pediu.
struct SurfaceItemView: View {
    let item: SurfaceItem
    let tone: ToneInk
    let look: SurfaceSetup.Look
    let ending: SurfaceSetup.Ending
    let moment: Moment
    var barWidth: CGFloat = 84
    var markSize: CGFloat = 17
    var size: CGFloat = 16
    var gap: CGFloat = 8
    /// Na barra de menu o texto segue a tinta da barra, e o aviso é um ponto.
    var plainInk: Color?

    @Environment(\.zoom) private var zoom

    private var ok: OkInk { IslandInk.ok }
    private var isOut: Bool { if case .signedOut = item.lane.state { true } else { false } }

    var body: some View {
        HStack(spacing: zoom(gap)) {
            MarkView(mark: item.lane.mark, size: markSize, color: tone.mark).opacity(isOut ? 0.5 : 1)
            if item.isShort { Text(item.quota?.title(among: item.lane.quotas) ?? "").font(OkFont.text(12, 560)).foregroundStyle(ink.opacity(0.75)) }
            if look == .bars, let quota = item.quota, !isOut {
                GaugeBar(reading: GaugeReading(quota.course.at(0)), tone: tone, height: 6, track: IslandInk.track).frame(width: zoom(barWidth))
            }
            Text(number).okNumber(size, 590).foregroundStyle(alarmed && plainInk == nil ? ok.bad : ink)
                .contentTransition(.numericText())
            if plainInk != nil, alarmed { Circle().fill(ok.alarmColor).frame(width: zoom(6), height: zoom(6)) }
            if let when { Text(when).font(OkFont.text(12, 560)).foregroundStyle(plainInk ?? (alarmed ? ok.bad : ok.ink2)) }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Sentences(moment).about(item.lane))
    }

    private var ink: Color { plainInk ?? ok.ink }
    private var alarmed: Bool { item.runsOut || isOut }

    private var number: String {
        if isOut { return "?" }
        guard let quota = item.quota else { return item.lane.balance ?? "–" }
        return "\(Int(quota.course.left.rounded()))" + (look == .numbers ? "%" : "")
    }

    private var when: String? {
        guard ending != .never else { return nil }
        if isOut { return Sentences(moment).status(item.lane).text }
        guard let lasts = item.quota?.course.lasts(), item.lane.isReliable, ending == .always || lasts.runsOut else { return nil }
        let date = moment.date(lasts.until)
        if lasts.runsOut { return lasts.until <= 0 ? L("acabou") : LF("acaba %@", moment.brief(date)) }
        return moment.isFar(date) ? LF("renova em %@", moment.brief(date)) : LF("renova %@", moment.brief(date))
    }
}

/// O que a ilha diz quando algo acontece.
struct IslandNews: Equatable, Identifiable {
    let id = UUID()
    let accountId: String
    let mark: ProviderMark
    let text: String
    let isAlarm: Bool
    let reading: GaugeReading?
    let left: Int?
}

/// A ilha fechada.
struct IslandPill: View {
    @ObservedObject var appModel: AppModel
    var news: IslandNews?
    /// Os renders e a prévia pedem outras contas ou outro jeito.
    var setup: SurfaceSetup?
    var lanes: [AccountLane]?
    let moment: Moment

    @Environment(\.zoom) private var zoom

    private var ok: OkInk { IslandInk.ok }

    var body: some View {
        let setup = setup ?? appModel.display.island, items = SurfaceItem.resolve(setup, lanes: lanes ?? appModel.lanes(now: moment.now), order: appModel.orderedProviders.map(\.id))
        Group {
            if let news { newsLine(news) } else { line(items, setup) }
        }
        .padding(.horizontal, zoom(18))
        .frame(minWidth: zoom(120))
        .frame(height: zoom(36))
        .padding(.bottom, news == nil && setup.look == .edge && !items.isEmpty ? zoom(8) : 0)
        .overlay(alignment: .bottom) { if news == nil, setup.look == .edge, let first = items.first { edge(first) } }
        .background(IslandShape(radius: zoom(14)).fill(.black))
        .foregroundStyle(ok.ink)
        .fixedSize()
        .environment(\.colorScheme, .dark)
    }

    private func line(_ items: [SurfaceItem], _ setup: SurfaceSetup) -> some View {
        HStack(spacing: zoom(24)) {
            ForEach(items) { item in
                SurfaceItemView(item: item, tone: appModel.tone(item.lane.id, left: item.quota?.course.left, ok), look: setup.look, ending: setup.ending,
                                moment: moment, barWidth: Self.barWidth(items.count))
            }
            if items.isEmpty {
                if appModel.lanes(now: moment.now).isEmpty { BrandMark(size: 13) } else { Text(L("Nenhuma conta")).font(OkFont.text(13, 540)).foregroundStyle(ok.ink2) }
            }
        }
    }

    static func barWidth(_ count: Int) -> CGFloat { [150, 150, 84, 66, 52][min(4, max(0, count))] }

    private func edge(_ item: SurfaceItem) -> some View {
        GaugeBar(reading: GaugeReading(item.quota?.course.at(0) ?? .init(left: 0, keep: 0, miss: 0)), tone: appModel.tone(item.lane.id, left: item.quota?.course.left, ok),
                 height: 3, track: IslandInk.track)
            .padding(.horizontal, zoom(16))
            .padding(.bottom, zoom(7))
    }

    private func newsLine(_ news: IslandNews) -> some View {
        let tone = appModel.tone(news.accountId, left: news.left.map(Double.init), ok)
        return HStack(spacing: zoom(8)) {
            MarkView(mark: news.mark, size: 17, color: tone.mark)
            if let reading = news.reading { GaugeBar(reading: reading, tone: tone, height: 6, track: IslandInk.track).frame(width: zoom(110)) }
            if let left = news.left { Text(verbatim: "\(left)").okNumber(16, 590).foregroundStyle(news.isAlarm ? ok.bad : ok.ink) }
            Text(news.text).font(OkFont.text(12, 560)).foregroundStyle(news.isAlarm ? ok.bad : ok.ink)
        }
    }
}

/// Reta em cima, onde encosta na borda da tela; redonda embaixo.
struct IslandShape: Shape {
    var radius: CGFloat

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous).path(in: rect)
    }
}

// MARK: - Aberta

/// Todas as contas. O título da coluna ordena, a linha se arrasta, o círculo diz quem fica à vista
/// quando ela fecha.
struct IslandOpen: View {
    static let width: CGFloat = 684
    static let rowHeight: CGFloat = 32

    @ObservedObject var appModel: AppModel
    let moment: Moment
    /// Clicar numa linha abre o menu naquela conta.
    let open: (String) -> Void
    let adjust: () -> Void
    /// Enquanto se arrasta, a ilha não pode fechar.
    var holding: (Bool) -> Void = { _ in }
    /// Só para os renders.
    var initialHover: String?

    @Environment(\.zoom) private var zoom
    @State private var hovered: String?
    @State private var isFull = false
    @State private var isDragging = false
    @State private var orderBefore: ([String], AccountSort)?

    private var ok: OkInk { IslandInk.ok }

    var body: some View {
        let lanes = appModel.shownLanes(now: moment.now), shown = onIsland(lanes)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: zoom(8)) {
                Text(title(lanes)).okTitle(16).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: zoom(14))
                UndoButton(appModel: appModel, height: 28)
                Button(action: adjust) {
                    HStack(spacing: zoom(6)) {
                        IconView(icon: .gear, size: 15)
                        Text(L("Ajustar")).font(OkFont.text(12.5, 560))
                    }
                    .padding(.leading, zoom(9)).padding(.trailing, zoom(11))
                    .frame(height: zoom(28))
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.1)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(height: zoom(34))
            .padding(.leading, zoom(10))
            .padding(.trailing, zoom(6))
            titles.frame(height: zoom(30))
            if lanes.isEmpty {
                Text(L("Nenhuma conta ligada ainda.")).font(OkFont.text(13)).foregroundStyle(ok.ink2).padding(zoom(10))
            }
            Reorderable(items: lanes, axis: .vertical, step: zoom(Self.rowHeight), move: { appModel.arrange($0) }) { holding in
                isDragging = holding
                self.holding(holding)
                AccountMover(appModel: appModel).hold(holding, before: $orderBefore)
            } row: { lane, isHeld in
                row(lane, isOn: shown.contains(lane.id), isHeld: isHeld)
            }
        }
        .padding(.horizontal, zoom(14))
        .padding(.top, zoom(14))
        .padding(.bottom, zoom(13))
        .frame(width: zoom(Self.width))
        .background(IslandShape(radius: zoom(22)).fill(.black))
        .foregroundStyle(ok.ink)
        .environment(\.colorScheme, .dark)
        .onAppear { hovered = initialHover }
        .animation(.easeOut(duration: 0.2), value: appModel.orderToRestore == nil)
    }

    private func onIsland(_ lanes: [AccountLane]) -> Set<String> { Set(appModel.surfaceItems(.island, lanes: appModel.lanes(now: moment.now)).map(\.lane.id)) }

    private func title(_ lanes: [AccountLane]) -> String {
        if appModel.orderToRestore != nil { return L("Ordem nova na ilha, no menu e nas telas.") }
        if isFull { return L("Cabem quatro. Tire uma para pôr outra.") }
        if let lane = lanes.first(where: { $0.id == hovered }) { return Sentences(moment).about(lane) }
        return Sentences(moment).verdict(lanes)
    }

    private var gap: CGFloat { zoom(9) }

    /// Cada coluna é a soma do que as linhas põem nela. Levar só o total para o tamanho escolhido
    /// arredondaria diferente, e os títulos sairiam do lugar.
    private var titles: some View {
        let who = zoom(9) + gap + zoom(18) + gap + zoom(114) + gap, main = zoom(96) + gap + zoom(27) + gap, other = zoom(44) + gap + zoom(23) + gap
        return HStack(spacing: 0) {
            SortTab(appModel: appModel, sort: .mine).frame(width: who, alignment: .leading).offset(x: zoom(-7))
            SortTab(appModel: appModel, sort: .leastLeft).frame(width: main + zoom(11) - zoom(14), alignment: .leading).offset(x: zoom(-8))
            Text(verbatim: "5\u{a0}h").font(OkFont.text(12, 540)).foregroundStyle(ok.ink2)
                // Esta coluna tem folga, e cede quando os títulos ao lado pedem mais do que cabe.
                .frame(maxWidth: other + zoom(11), alignment: .leading).padding(.leading, zoom(14)).layoutPriority(1)
            HStack(spacing: 0) {
                SortTab(appModel: appModel, sort: .endsFirst)
                SortTab(appModel: appModel, sort: .renewsFirst)
            }
            .fixedSize()
            Spacer(minLength: 0)
            Text(L("na ilha")).font(OkFont.text(12, 540)).foregroundStyle(ok.ink2).fixedSize()
        }
        .padding(.horizontal, zoom(10))
    }

    private func row(_ lane: AccountLane, isOn: Bool, isHeld: Bool) -> some View {
        let tone = appModel.tone(lane.id, left: lane.main?.course.left, ok), hot = isHeld || (hovered == lane.id && !isDragging), full = appModel.display.island.isFull
        return HStack(spacing: gap) {
            Grip(height: 12).frame(width: zoom(9)).opacity(hot ? 0.95 : 0.42)
            MarkView(mark: lane.mark, size: 17, color: tone.mark).frame(width: zoom(18)).opacity(lane.isReliable ? 1 : 0.5)
            Text(lane.name).font(OkFont.text(13.5, 550)).inOneLine().frame(width: zoom(114), alignment: .leading)
            gauges(lane, tone)
            // Os 173 de sempre, menos o que os arredondamentos das outras colunas pedirem.
            LaneTimeline(lane: lane, moment: moment).frame(height: zoom(16)).frame(maxWidth: zoom(173)).padding(.leading, zoom(13)).layoutPriority(1)
            Spacer(minLength: 0)
            Button {
                isFull = !appModel.toggle(lane.id, on: .island)
            } label: {
                CheckMark(isOn: isOn, size: 17).frame(width: zoom(32), height: zoom(Self.rowHeight)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(full && !isOn ? 0.4 : 1)
            .padding(.trailing, zoom(-5))
            .help(isOn ? LF("Tirar %@ da ilha", lane.name) : LF("Pôr %@ na ilha", lane.name))
            .accessibilityLabel(isOn ? LF("Tirar %@ da ilha", lane.name) : LF("Pôr %@ na ilha", lane.name))
        }
        .padding(.horizontal, zoom(10))
        .frame(width: zoom(Self.width) - 2 * zoom(14), height: zoom(Self.rowHeight))
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isHeld ? Color(hex: 0x26282B) : hot ? Color(hex: 0x16171A) : .clear))
        .contentShape(Rectangle())
        .onHover { inside in
            guard !isDragging else { return }
            if inside { hovered = lane.id; isFull = false } else if hovered == lane.id { hovered = nil }
        }
        .onTapGesture { open(lane.id) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func gauges(_ lane: AccountLane, _ tone: ToneInk) -> some View {
        if let main = lane.main {
            GaugeBar(reading: GaugeReading(main.course.at(0)), tone: tone, height: 6, track: IslandInk.track).frame(width: zoom(96)).opacity(lane.isReliable ? 1 : 0.45)
            ColumnNumber(text: lane.isReliable || main.isAssumed ? "\(Int(main.course.left.rounded()))" : "?", size: 15.5, width: 27)
                .foregroundStyle(lane.runsOut ? ok.bad : ok.ink)
        } else {
            Text(lane.balance ?? "").okNumber(15.5, 580).frame(width: zoom(132), alignment: .leading)
        }
        if let other = lane.prefersShort ? lane.long : lane.short, lane.main != nil {
            GaugeBar(reading: GaugeReading(other.course.at(0)), tone: tone, height: 4, track: IslandInk.track).frame(width: zoom(44)).padding(.leading, zoom(11)).opacity(lane.isReliable ? 1 : 0.45)
            ColumnNumber(text: "\(Int(other.course.left.rounded()))", size: 13.5, width: 23)
                .foregroundStyle(lane.isReliable && other.course.endsAt != nil ? ok.bad : ok.ink2)
        } else {
            Color.clear.frame(width: zoom(11) + zoom(44) + gap + zoom(23), height: 1)
        }
    }
}

/// Um número numa coluna estreita, encostado à direita. "100" não cabe por um tico: passa para a
/// esquerda, onde há respiro, em vez de quebrar em duas linhas.
struct ColumnNumber: View {
    let text: String
    let size: CGFloat
    let width: CGFloat

    @Environment(\.zoom) private var zoom

    var body: some View { Text(verbatim: text).okNumber(size, 580).fixedSize().frame(width: zoom(width), alignment: .trailing) }
}

/// Os próximos sete dias numa linha: vermelho é o tempo sem cota, o poste é a renovação.
struct LaneTimeline: View {
    let lane: AccountLane
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        Canvas { context, size in
            guard lane.isReliable, let course = lane.main?.course, let reset = course.reset else { return }
            let k = zoom.factor, width = 112 * k, middle = size.height / 2 - 0.5
            func x(_ hours: Double) -> CGFloat { min(1, max(0, hours / 168)) * width }
            let end = course.endsAt, stop = x(end ?? reset), far = moment.isFar(moment.date(reset))
            let pole = max(x(reset), end == nil ? 0 : stop + 5 * k)
            let line = Path(CGRect(x: 0, y: middle, width: stop, height: 1))
            if far, end == nil {
                context.fill(line, with: .linearGradient(Gradient(stops: [.init(color: ok.ink3, location: 0.7), .init(color: ok.ink3.opacity(0), location: 1)]),
                                                         startPoint: .zero, endPoint: CGPoint(x: stop, y: 0)))
            } else {
                context.fill(line, with: .color(ok.ink3))
            }
            if end != nil {
                context.fill(Path(roundedRect: CGRect(x: stop, y: middle - 2 * k, width: pole - stop, height: 5 * k), cornerRadius: 1), with: .color(ok.alarmColor))
            }
            if !far { context.fill(Path(CGRect(x: pole, y: middle - 4.5 * k, width: 1.5, height: 10 * k)), with: .color(ok.ink)) }
            context.draw(Text(moment.brief(moment.date(reset))).font(OkFont.text(12).at(zoom)).foregroundStyle(ok.ink2), at: CGPoint(x: pole + 8 * k, y: size.height / 2), anchor: .leading)
        }
        .accessibilityHidden(true)
    }
}
