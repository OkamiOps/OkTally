import SwiftUI

/// O que aparece na ilha e na barra de menu, com a prévia de verdade em cima.
struct SurfacesScreen: View {
    @ObservedObject var appModel: AppModel
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var surface = Surface.island
    @State private var onNotch = NotchHUDController.notchScreen() != nil
    /// Tentou pôr uma quinta conta.
    @State private var isTooMany = false

    private var isOff: Bool { surface == .island && !appModel.display.showsIsland }

    var body: some View {
        let lanes = appModel.lanes(now: moment.now).filter { $0.main != nil || $0.balance != nil || $0.needsLogin }
        VStack(alignment: .leading, spacing: zoom(14)) {
            VStack(alignment: .leading, spacing: zoom(5)) {
                ScreenTitle(title)
                Text(isTooMany && appModel.display[surface].isFull ? L("Cabem quatro. Tire uma para pôr outra.") : L("Toque numa conta para pôr ou tirar."))
                    .font(OkFont.text(14)).foregroundStyle(ok.ink2)
            }
            .padding(.horizontal, zoom(10))
            SurfaceStage(appModel: appModel, moment: moment, surface: $surface, onNotch: $onNotch)
            HStack(alignment: .top, spacing: zoom(22)) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: zoom(14)) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: zoom(210)), spacing: zoom(9))], spacing: zoom(9)) {
                            WorstTile(appModel: appModel, surface: surface, lanes: lanes, toggle: toggle)
                            ForEach(appModel.accountSort.sorted(lanes)) { lane in SurfaceTile(appModel: appModel, surface: surface, lane: lane, toggle: toggle) }
                        }
                        .padding(1.5)
                        if surface == .island {
                            Text(L("Na própria ilha também dá: passe o mouse nela, toque no círculo para pôr ou tirar e arraste a linha para mudar a ordem."))
                                .font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true).padding(.horizontal, zoom(4))
                        }
                    }
                }
                // Tudo o que o painel deixar. Só com as contas, a pilha dava metade da largura a cada um.
                .frame(maxWidth: .infinity)
                SurfacePanel(appModel: appModel, surface: surface, lanes: lanes, moment: moment)
            }
        }
        .padding(.top, zoom(10))
        .padding(.horizontal, zoom(22))
        .padding(.bottom, zoom(22))
        .onChange(of: surface) { isTooMany = false }
    }

    private func toggle(_ id: String) { isTooMany = !appModel.toggle(id, on: surface) }

    private var title: String {
        if isOff { return L("A ilha está desligada.") }
        let setup = appModel.display[surface], names = setup.ordered(by: appModel.orderedProviders.map(\.id)).map { $0 == SurfaceSetup.worst ? L("quem está pior") : appModel.accountName($0) }
        let who = names.isEmpty ? L("Nenhuma conta") : names.count > 3 ? L("quatro contas") : AppLanguage.current.list(names)
        return String(format: surface == .island ? L("%@ na ilha.") : L("%@ na barra de menu."), who.prefix(1).uppercased() + who.dropFirst())
    }
}

// MARK: - A prévia

private struct SurfaceStage: View {
    @ObservedObject var appModel: AppModel
    let moment: Moment
    @Binding var surface: Surface
    @Binding var onNotch: Bool

    @Environment(\.zoom) private var zoom
    @State private var natural = CGSize(width: 300, height: 36)

    var body: some View {
        GeometryReader { proxy in
            // Grande, mas inteira: encolhe junto com a janela e com quantas contas houver. Desenhada
            // maior, e não ampliada: ampliado, o texto sai borrado.
            let fit = max(0.8 * zoom.factor, min((surface == .island ? 2 : 1.9) * zoom.factor, (proxy.size.width - zoom(90)) / max(1, natural.width)))
            let large = Zoom(factor: fit, snaps: false)
            ZStack(alignment: .top) {
                Wallpaper(window: CGRect(x: 90, y: 420, width: 800, height: 110))
                if surface == .bar { bar(large).frame(maxWidth: .infinity, alignment: .trailing).background(Color(hex: 0x041218).opacity(0.4)) }
                if surface == .island, appModel.display.showsIsland { island.environment(\.zoom, large) }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            // O tamanho natural, sem zoom, é o que decide o zoom.
            .background(alignment: .top) {
                Group { if surface == .bar { bar(Zoom()) } else { island.environment(\.zoom, Zoom()) } }
                    .fixedSize().hidden()
                    .onGeometryChange(for: CGSize.self, of: \.size) { natural = $0 }
            }
            .overlay(alignment: .bottom) { controls.padding(zoom(14)) }
        }
        .frame(height: zoom(168))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.25), value: appModel.display.island)
        .animation(.easeOut(duration: 0.25), value: appModel.display.bar)
        .animation(.easeOut(duration: 0.25), value: appModel.islandNews)
    }

    private var controls: some View {
        HStack {
            OkSegmented(label: L("O que ajustar"), options: [.init(Surface.island, L("Ilha")), .init(.bar, L("Barra de menu"))], selection: surface,
                        height: 26, padding: 11, size: 13, radius: 9) { surface = $0 }
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0x06141A).opacity(0.72)))
            Spacer()
            if surface == .island {
                OkSegmented(label: L("Ver em qual tela"), options: [.init(false, L("Monitor")), .init(true, L("MacBook com notch"))], selection: onNotch,
                            height: 26, padding: 11, size: 13, radius: 9) { onNotch = $0 }
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0x06141A).opacity(0.72)))
            }
        }
    }

    @ViewBuilder
    private var island: some View {
        if onNotch { NotchPreview(appModel: appModel, moment: moment) } else { IslandPill(appModel: appModel, news: appModel.islandNews, moment: moment) }
    }

    private func bar(_ zoom: Zoom) -> some View {
        let items = appModel.surfaceItems(.bar, lanes: appModel.lanes(now: moment.now)), setup = appModel.display.bar, ink = MenuBarItem.ink(onDarkBar: true)
        return HStack(spacing: zoom(16)) {
            HStack(spacing: zoom(12)) {
                if items.isEmpty { BrandMark(size: 14) }
                ForEach(items) { item in
                    SurfaceItemView(item: item, tone: appModel.tone(item.lane.id, left: item.quota?.course.left, .dark), look: setup.look, ending: setup.ending, moment: moment,
                                    barWidth: 34, markSize: 16, size: 14.5, gap: 6, plainInk: ink)
                }
            }
            Image(systemName: "wifi").font(.system(size: zoom(13), weight: .medium))
            Image(systemName: "battery.75percent").font(.system(size: zoom(15), weight: .regular))
            Text(verbatim: "\(moment.calendarDay(moment.now).replacingOccurrences(of: ",", with: ""))  \(moment.clock(moment.now))").font(OkFont.text(13.5, 500))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, zoom(18))
        .frame(height: zoom(34))
        .fixedSize()
        .environment(\.zoom, zoom)
        .accessibilityHidden(true)
    }
}

/// A ilha dividida pela câmera, como ela fica num MacBook.
private struct NotchPreview: View {
    @ObservedObject var appModel: AppModel
    let moment: Moment

    @Environment(\.zoom) private var zoom

    private var ok: OkInk { IslandInk.ok }

    var body: some View {
        let setup = appModel.display.island, items = appModel.surfaceItems(.island, lanes: appModel.lanes(now: moment.now)), half = (items.count + 1) / 2, edge = setup.look == .edge && !items.isEmpty
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                side(Array(items.prefix(half)), items.count, setup).frame(maxWidth: .infinity, alignment: .leading)
                Circle().fill(Color(hex: 0x14202B)).frame(width: zoom(9), height: zoom(9)).overlay(Circle().stroke(Color(hex: 0x06080A), lineWidth: zoom(2))).frame(width: zoom(185))
                side(Array(items.dropFirst(half)), items.count, setup).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: zoom(38))
            if edge, let first = items.first, let quota = first.quota {
                GaugeBar(reading: GaugeReading(quota.course.at(0)), tone: appModel.tone(first.lane.id, left: quota.course.left, ok), height: 3, track: IslandInk.track).padding(.bottom, zoom(7))
            }
        }
        .padding(.horizontal, zoom(18))
        .background(IslandShape(radius: zoom(14)).fill(.black))
        .foregroundStyle(ok.ink)
        .fixedSize()
    }

    private func side(_ items: [SurfaceItem], _ count: Int, _ setup: SurfaceSetup) -> some View {
        HStack(spacing: zoom(20)) {
            ForEach(items) { item in
                SurfaceItemView(item: item, tone: appModel.tone(item.lane.id, left: item.quota?.course.left, ok), look: setup.look, ending: setup.ending == .always ? .always : .never,
                                moment: moment, barWidth: NotchCompactSide.barWidth(count))
            }
        }
        .padding(.horizontal, zoom(4))
    }
}

// MARK: - As contas

private struct SurfaceTile: View {
    @ObservedObject var appModel: AppModel
    let surface: Surface
    let lane: AccountLane
    let toggle: (String) -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let setup = appModel.display[surface], short = setup.shortFor.contains(lane.id) ? lane.short : nil, quota = short ?? lane.main
        let tone = appModel.tone(lane.id, left: quota?.course.left, ok)
        Tile(name: lane.name, mark: lane.mark, markColor: tone.mark, tint: tone.strong, place: appModel.place(of: lane.id, on: surface), isFull: setup.isFull, toggle: { toggle(lane.id) }) {
            if let quota, lane.isReliable || quota.isAssumed {
                HStack(spacing: zoom(9)) {
                    GaugeBar(reading: GaugeReading(quota.course.at(0)), tone: tone, height: 5)
                    Text((short == nil ? "" : quota.title(among: lane.quotas) + ": ") + "\(Int(quota.course.left.rounded()))%").font(OkFont.text(12.5, 560)).fixedSize()
                }
                .foregroundStyle(ok.ink2)
            } else {
                Text(lane.balance ?? L("sem leitura")).font(OkFont.text(12.5)).foregroundStyle(ok.ink2)
            }
        }
    }
}

private struct WorstTile: View {
    @ObservedObject var appModel: AppModel
    let surface: Surface
    let lanes: [AccountLane]
    let toggle: (String) -> Void

    @Environment(\.ok) private var ok

    var body: some View {
        let setup = appModel.display[surface]
        let now = appModel.surfaceItems(surface).first { $0.pick == SurfaceSetup.worst }?.lane ?? SurfaceItem.worst(of: lanes.filter { !setup.picks.contains($0.id) })
        Tile(name: L("Quem está pior"), mark: .attention, markColor: ok.ink, tint: ok.ink, place: appModel.place(of: SurfaceSetup.worst, on: surface), isFull: setup.isFull,
             toggle: { toggle(SurfaceSetup.worst) }) {
            Text(now.map { LF("agora, %@", $0.name) } ?? L("muda sozinho")).font(OkFont.text(12.5)).foregroundStyle(ok.ink2).lineLimit(1)
        }
    }
}

/// Ligada, tem contorno e luz da própria cor; desligada, é neutra.
private struct Tile<Content: View>: View {
    let name: String
    let mark: ProviderMark
    let markColor: Color
    let tint: Color
    /// Em que posição ela aparece, a partir de 1.
    let place: Int?
    let isFull: Bool
    let toggle: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous), isOn = place != nil
        Button(action: toggle) {
            HStack(spacing: zoom(13)) {
                MarkView(mark: mark, size: 23, color: markColor)
                VStack(alignment: .leading, spacing: zoom(2)) {
                    Text(name).font(OkFont.text(13.5, 570)).foregroundStyle(ok.ink).inOneLine()
                    content.frame(height: zoom(16))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let place {
                    Text(verbatim: "\(place)").font(OkFont.text(12, 620)).foregroundStyle(ok.on).frame(width: zoom(20), height: zoom(20)).background(Circle().fill(ok.solid))
                } else {
                    Circle().strokeBorder(ok.ink3, lineWidth: 1.25).opacity(0.7).frame(width: zoom(20), height: zoom(20))
                }
            }
            .padding(.horizontal, zoom(15))
            .frame(height: zoom(64))
            .background { shape.fill(isHovering && !isOn ? ok.raise2 : ok.raise).overlay { if isOn { shape.fill(tint.opacity(0.13)) } } }
            .overlay { if isOn { shape.stroke(tint.opacity(0.72), lineWidth: 1.5) } else { shape.strokeBorder(ok.grid, lineWidth: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isFull && !isOn ? 0.5 : 1)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isOn)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Os ajustes

private struct SurfacePanel: View {
    private static let rowHeight: CGFloat = 42
    private static let width: CGFloat = 346

    @ObservedObject var appModel: AppModel
    let surface: Surface
    let lanes: [AccountLane]
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var orderBefore: ([String], AccountSort)?

    private var setup: SurfaceSetup { appModel.display[surface] }

    var body: some View {
        SidePanel(width: Self.width) {
            FillingScroll {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(L("Nesta ordem")).font(OkFont.text(13.5, 560)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        UndoButton(appModel: appModel)
                    }
                    .frame(height: zoom(30))
                    chosen
                    Rule().padding(.top, zoom(6))
                    line(L("Formato")) {
                        OkSegmented(label: L("Formato"), options: surface == .island ? [.init(.bars, L("Barras")), .init(.numbers, L("Números")), .init(.edge, L("Linha"))]
                                    : [.init(.numbers, L("Números")), .init(.bars, L("Barras"))], selection: setup.look, height: 26, padding: 11, size: 13, radius: 9) { look in edit { $0.look = look } }
                    }
                    Rule()
                    VStack(alignment: .leading, spacing: zoom(9)) {
                        Text(L("Escrever quando acaba")).font(OkFont.text(13.5, 560))
                        OkSegmented(label: L("Escrever quando acaba"), options: [.init(SurfaceSetup.Ending.whenShort, L("Só se for faltar")), .init(.always, L("Sempre")), .init(.never, L("Nunca"))],
                                    selection: setup.ending, height: 26, padding: 11, size: 13, radius: 9) { ending in edit { $0.ending = ending } }
                    }
                    .padding(.vertical, zoom(9))
                    if surface == .island { island }
                }
            }
        }
    }

    private func edit(_ change: (inout SurfaceSetup) -> Void) {
        var next = setup
        change(&next)
        appModel.display[surface] = next
    }

    private func line(_ title: String, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: zoom(12)) {
            Text(title).font(OkFont.text(13.5, 560)).fixedSize()
            Spacer(minLength: 0)
            control()
        }
        .frame(minHeight: zoom(30))
        .padding(.vertical, zoom(9))
    }

    // MARK: - Quem aparece

    @ViewBuilder
    private var chosen: some View {
        let order = setup.ordered(by: appModel.orderedProviders.map(\.id)), mine = order.compactMap { id in lanes.first { $0.id == id } }
        if order.isEmpty {
            Text(L("Nenhuma ainda. Toque numa conta ao lado.")).font(OkFont.text(13)).foregroundStyle(ok.ink2).padding(.vertical, zoom(8))
        }
        Reorderable(items: mine, axis: .vertical, step: zoom(Self.rowHeight), move: move) { holding in
            AccountMover(appModel: appModel).hold(holding, before: $orderBefore)
        } row: { lane, isHeld in
            row(lane, mine, isHeld)
        }
        if order.contains(SurfaceSetup.worst) {
            HStack(spacing: zoom(8)) {
                MarkView(mark: .attention, size: 17, color: ok.ink)
                Text(L("Quem está pior")).font(OkFont.text(13.5))
            }
            .padding(.leading, mine.count > 1 ? zoom(15) : 0)
            .frame(height: zoom(Self.rowHeight))
        }
    }

    private func row(_ lane: AccountLane, _ all: [AccountLane], _ isHeld: Bool) -> some View {
        let index = all.firstIndex { $0.id == lane.id } ?? 0, canMove = all.count > 1
        return HStack(spacing: zoom(8)) {
            if canMove { Grip(height: 13).opacity(0.6).frame(width: zoom(7)) }
            MarkView(mark: lane.mark, size: 17, color: appModel.tone(lane.id, ok).mark)
            Text(lane.name).font(OkFont.text(13.5)).inOneLine()
            Spacer(minLength: 0)
            if let long = lane.long, let short = lane.short {
                OkSegmented(label: L("Qual cota ver"), options: [.init(false, long.title(among: [long, short])), .init(true, short.title(among: [long, short]))],
                            selection: setup.shortFor.contains(lane.id) || lane.prefersShort, height: 22, padding: 8, size: 12) { usesShort in
                    edit { if usesShort { $0.shortFor.insert(lane.id) } else { $0.shortFor.remove(lane.id) } }
                }
                .fixedSize()
            }
            if canMove {
                HStack(spacing: 0) {
                    arrow(.up, LF("Subir %@", lane.name), index > 0) { shift(all, index, -1) }
                    arrow(.down, LF("Descer %@", lane.name), index < all.count - 1) { shift(all, index, 1) }
                }
                .padding(.trailing, zoom(-6))
            }
        }
        .frame(width: zoom(Self.width) - 2 * zoom(20), height: zoom(Self.rowHeight))
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(isHeld ? ok.raise2 : ok.raise).padding(.horizontal, zoom(-8)))
        .contentShape(Rectangle())
    }

    private func arrow(_ icon: OkIcon, _ label: String, _ isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { IconView(icon: icon, size: 14, weight: 1.8).frame(width: zoom(24), height: zoom(30)).contentShape(Rectangle()) }
            .buttonStyle(.plain).disabled(!isOn).opacity(isOn ? 1 : 0.25).help(label).accessibilityLabel(label)
    }

    private func shift(_ all: [AccountLane], _ index: Int, _ by: Int) {
        var ids = all.map(\.id)
        let before = (appModel.orderedProviders.map(\.id), appModel.accountSort)
        ids.swapAt(index, index + by)
        move(ids)
        appModel.offerUndo(of: before.0, before.1)
    }

    /// A ordem é a das contas, no app inteiro: aqui só trocam de lugar as que estão à vista.
    private func move(_ ids: [String]) { appModel.arrange(ids) }

    // MARK: - Só da ilha

    @ViewBuilder
    private var island: some View {
        let display = appModel.display
        Rule()
        line(L("Abre")) {
            OkSegmented(label: L("Abre"), options: [.init(false, L("Com o mouse")), .init(true, L("Com um clique"))], selection: display.islandOpensOnClick,
                        height: 26, padding: 11, size: 13, radius: 9) { display.islandOpensOnClick = $0 }
        }
        Rule()
        line(L("Em qual tela")) {
            OkSegmented(label: L("Em qual tela"), options: [.init(false, L("Principal")), .init(true, L("Todas"))], selection: display.islandOnEveryScreen,
                        height: 26, padding: 11, size: 13, radius: 9) { display.islandOnEveryScreen = $0 }
        }
        if let place = display.islandPlace {
            Rule()
            line(L("Lugar")) {
                Text(abs(place - 0.5) < 0.005 ? L("no centro") : place < 0.5 ? L("para a esquerda") : L("para a direita")).font(OkFont.text(12.5)).foregroundStyle(ok.ink2).fixedSize()
                PlaceSlider(place: place) { display.moveIslands?($0) }
            }
        }
        Rule()
        line(L("Avisar pela ilha")) {
            OkButton(title: L("Ver um aviso"), height: 26, padding: 10, size: 12.5) { appModel.showSampleNews(now: moment.now) }
            OkSwitch(label: L("Avisar pela ilha"), isOn: display.islandTellsNews) { display.islandTellsNews.toggle() }
        }
        Rule()
        line(L("Mostrar a ilha")) { OkSwitch(label: L("Mostrar a ilha"), isOn: display.showsIsland) { display.showsIsland.toggle() } }
    }
}

extension AppModel {
    /// Em que posição uma conta aparece, a partir de 1.
    func place(of pick: String, on surface: Surface) -> Int? {
        display[surface].ordered(by: orderedProviders.map(\.id)).firstIndex(of: pick).map { $0 + 1 }
    }

    /// Um aviso de mentira, na ilha de verdade.
    func showSampleNews(now: Date = Date()) {
        guard let lane = surfaceItems(.island).first?.lane ?? shownLanes(now: now).first else { return }
        tellOnIsland(IslandNews(accountId: lane.id, mark: lane.mark, text: LF("%@ voltou", lane.name), isAlarm: false,
                                reading: GaugeReading(.init(left: 100, keep: 100, miss: 0)), left: 100), isSample: true)
    }
}

/// Uma ilhazinha que corre pela borda da tela.
private struct PlaceSlider: View {
    let place: Double
    let move: (Double) -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        GeometryReader { proxy in
            let thumb = zoom(30), room = proxy.size.width - thumb
            ZStack(alignment: .leading) {
                Capsule().fill(ok.off).frame(height: zoom(3))
                UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5, style: .continuous).fill(ok.solid)
                    .frame(width: thumb, height: zoom(12)).offset(x: room * place, y: 1)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let next = min(1, max(0, (drag.location.x - thumb / 2) / max(1, room)))
                // O centro puxa.
                move(abs(next - 0.5) < 0.04 ? 0.5 : next)
            })
        }
        .frame(width: zoom(118), height: zoom(24))
        .accessibilityElement()
        .accessibilityLabel(L("Lugar da ilha na largura da tela"))
        .accessibilityValue("\(Int(place * 100))%")
        .accessibilityAdjustableAction { move(min(1, max(0, place + ($0 == .increment ? 0.05 : -0.05)))) }
    }
}
