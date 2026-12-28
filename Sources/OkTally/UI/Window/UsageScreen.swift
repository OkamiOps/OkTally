import SwiftUI

/// Quantos tokens, de quem e em que dia.
struct UsageScreen: View {
    @ObservedObject var appModel: AppModel
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let year = appModel.usageYear(now: moment.now)
        ScrollView(showsIndicators: false) {
            Group {
                if year.sources.isEmpty {
                    empty
                } else {
                    UsageBoard(appModel: appModel, year: year, words: UsageWords(moment: moment, year: year))
                }
            }
            .padding(.top, zoom(10))
            .padding(.horizontal, zoom(32))
            .padding(.bottom, zoom(24))
        }
        .task { await appModel.loadAllAnalyticsIfStale() }
    }

    private var empty: some View {
        let isLoading = !appModel.analyticsLoadingProviderIds.isEmpty
        return VStack(alignment: .leading, spacing: zoom(10)) {
            ScreenTitle(isLoading ? L("Lendo seus tokens…") : L("Nenhum token contado ainda."))
            Text(isLoading ? L("A primeira leitura das conversas do Claude Code pode levar alguns segundos.")
                 : L("Contam tokens as contas do Claude Code, Codex, Cursor, Devin e OpenCode. O OkTally não inventa tokens a partir de cotas."))
                .font(OkFont.text(14)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: zoom(620), alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension AppModel {
    /// O ano em tokens de cada conta que os informa.
    func usageYear(now: Date) -> UsageYear {
        UsageYear(analyticsProviderIds.compactMap { id in
            analyticsByProvider[id].map { .init(id: id, name: tokenSourceName(id), analytics: $0, cost: costSummary(for: id)) }
        }, now: now)
    }

    /// No Claude os tokens vêm das conversas do Claude Code neste Mac, de qualquer conta.
    private func tokenSourceName(_ id: String) -> String {
        id == AccountKind.claude.rawValue ? "Claude Code" : accountName(id)
    }

    /// Contas que não dizem quantos tokens usam.
    func silentAboutTokens(besides year: UsageYear) -> [String] {
        let known = Set(analyticsProviderIds.compactMap(AccountID.kind(of:)))
        return orderedProviders.map(\.id).filter { id in
            errorKindByProvider[id] != .notConfigured && analyticsLoaders[id] == nil && !(AccountID.kind(of: id).map(known.contains) ?? false)
        }
    }
}

/// A tela inteira, com o que está escolhido nela: o período, um dia (ou semana) e uma fonte.
private struct UsageBoard: View {
    /// Um dia ou uma semana debaixo do mouse. No calendário é sempre um dia.
    struct Hover: Equatable {
        let span: Range<Int>
        var onCalendar = false
    }

    @ObservedObject var appModel: AppModel
    let year: UsageYear
    let words: UsageWords

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var period = UsageYear.Period.month
    @State private var pin: Range<Int>?
    @State private var hover: Hover?
    @State private var solo: String?

    private var one: UsageYear.Source? { year.sources.first { $0.id == solo } }
    private var focus: Range<Int>? { hover?.span ?? pin }
    private var isToday: Bool { pin == year.today..<year.today + 1 }

    var body: some View {
        let columns = year.columns(period), span = columns[0].lowerBound..<UsageYear.length
        VStack(alignment: .leading, spacing: 0) {
            header(span)
            UsageShares(appModel: appModel, year: year, words: words, period: period, columns: columns, focus: focus, solo: $solo)
                .padding(.top, zoom(12))
            UsageLanes(appModel: appModel, year: year, words: words, period: period, columns: columns, focus: focus, solo: $solo,
                       hover: { hover = $0.map { Hover(span: $0) } }, pick: toggle)
                .padding(.top, zoom(18))
            Rule().padding(.top, zoom(22))
            UsageCalendar(appModel: appModel, year: year, words: words, focus: focus, pin: $pin, hovered: hover, one: one,
                          hover: { hover = $0.map { Hover(span: $0..<$0 + 1, onCalendar: true) } }, pick: toggle)
                .padding(.top, zoom(18))
            Rule().padding(.top, zoom(14))
            UsagePortraits(appModel: appModel, year: year, words: words, span: span, pin: pin, one: one,
                           hover: { hover = $0.map { Hover(span: $0..<$0 + 1, onCalendar: true) } }, pick: toggle)
                .padding(.top, zoom(18))
            silent.padding(.top, zoom(14))
        }
        .onChange(of: year.sources.map(\.id)) { _, ids in if let solo, !ids.contains(solo) { self.solo = nil } }
    }

    private func toggle(_ span: Range<Int>) { pin = pin == span ? nil : span }

    private func header(_ span: Range<Int>) -> some View {
        let shown = focus ?? span
        return HStack(alignment: .center, spacing: zoom(12)) {
            ScreenTitle(words.title(year.tokens(shown, of: solo), in: period, focus: focus, solo: one?.name))
            Spacer(minLength: zoom(20))
            if pin != nil, !isToday { OkButton(title: L("Voltar ao período"), solid: true) { pin = nil } }
            OkSegmented(label: L("Período"), options: [.init(0, L("Hoje")), .init(1, LF("%d dias", 30)), .init(2, LF("%d dias", 90)), .init(3, L("12 meses"))],
                        selection: isToday && period == .month ? 0 : [UsageYear.Period.month: 1, .quarter: 2, .year: 3][period],
                        height: 26, padding: 12, size: 13, radius: 9) { choice in
                period = [.month, .month, .quarter, .year][choice]
                pin = choice == 0 ? year.today..<year.today + 1 : nil
                hover = nil
            }
        }
        .frame(minHeight: zoom(40))
    }

    @ViewBuilder
    private var silent: some View {
        let ids = appModel.silentAboutTokens(besides: year)
        let failed = appModel.analyticsUnavailableProviderIds.filter { id in !year.sources.contains { $0.id == id } }.sorted()
        let loading = appModel.analyticsLoadingProviderIds.sorted()
        VStack(alignment: .leading, spacing: zoom(6)) {
            if !loading.isEmpty { note(loading, LF("Lendo agora: %@.", names(loading))) }
            if !failed.isEmpty { note(failed, LF("Sem leitura de tokens agora: %@.", names(failed))) }
            if !ids.isEmpty { note(ids, ids.count == 1 ? LF("%@ não informa tokens.", names(ids)) : LF("%@ não informam tokens.", names(ids))) }
        }
    }

    private func names(_ ids: [String]) -> String { AppLanguage.current.list(ids.map(appModel.accountName)) }

    private func note(_ ids: [String], _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: zoom(9)) {
            HStack(spacing: zoom(6)) {
                ForEach(ids, id: \.self) { id in
                    MarkView(mark: AccountID.kind(of: id).map(ProviderMark.init(kind:)) ?? .attention, size: 14, color: appModel.tone(id, ok).mark)
                }
            }
            .opacity(0.75)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
            Text(text).font(OkFont.text(12.5)).foregroundStyle(ok.ink3).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Quem gastou

/// A barra larga é o que está escolhido; a fina é a referência, na mesma régua.
private struct UsageShares: View {
    @ObservedObject var appModel: AppModel
    let year: UsageYear
    let words: UsageWords
    let period: UsageYear.Period
    let columns: [Range<Int>]
    let focus: Range<Int>?
    @Binding var solo: String?

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    private struct Reference {
        let each: [Double]
        let text: String
    }

    var body: some View {
        let shown = year.each(focus ?? columns[0].lowerBound..<UsageYear.length).map(Double.init), reference = self.reference
        let total = shown.reduce(0, +), other = reference?.each.reduce(0, +) ?? 0, top = max(total, other, 1)
        let text = reference?.text ?? words.story(columns[0].lowerBound..<UsageYear.length) ?? "", hint = L("Toque numa cor para ver só ela")
        GeometryReader { proxy in
            // A linha de baixo tem barra e texto. Quando os dois não cabem, encolhem as duas barras
            // juntas: a proporção entre elas é o que se lê.
            let width = proxy.size.width, textWidth = OkFont.width(of: text, 12.5, zoom), room = width - textWidth - zoom(26) - (solo == nil ? 0 : zoom(110))
            let scale = other > 0 ? min(1, room / (width * other / top)) : 1, thin = width * other / top * scale
            let fitsHint = solo == nil && focus == nil && year.sources.count > 1 && thin + textWidth + OkFont.width(of: hint, 12.5, zoom) + zoom(40) < width
            VStack(alignment: .leading, spacing: zoom(3)) {
                segments(shown, width: max(zoom(30), width * max(0.015, total / top) * scale)).frame(height: barHeight)
                HStack(spacing: zoom(12)) {
                    if other > 0, let reference {
                        ThinBar(parts: zip(year.sources, reference.each).map { source, value in
                            .init(color: Color(usage: tone(source).strong.mixed(0.34, with: tone(source).deep)).opacity(isLit(source) ? 1 : 0.28), value: value)
                        })
                        .frame(width: thin)
                    }
                    Text(text).foregroundStyle(ok.ink2).lineLimit(1)
                    Spacer(minLength: 0)
                    if solo != nil {
                        OkButton(title: L("Ver todos"), solid: true, height: 26, padding: 11, size: 12.5) { solo = nil }
                    } else if fitsHint {
                        Text(hint).foregroundStyle(ok.ink3).lineLimit(1)
                    }
                }
                .font(OkFont.text(12.5))
                .frame(height: zoom(26))
            }
        }
        .frame(height: barHeight + zoom(3) + zoom(26))
        .animation(.spring(response: 0.38, dampingFraction: 0.9), value: focus)
        .animation(.spring(response: 0.38, dampingFraction: 0.9), value: period)
        .animation(.easeOut(duration: 0.2), value: solo)
    }

    /// O logo com o número, o respiro e a barra.
    private var barHeight: CGFloat { zoom(34) + zoom(5) + zoom(18) }
    private func tone(_ source: UsageYear.Source) -> AccountTone { appModel.accountTone(source.id, dark: ok.isDark) }
    private func isLit(_ source: UsageYear.Source) -> Bool { solo == nil || solo == source.id }

    /// Com um dia escolhido, um dia comum; com uma semana, uma semana comum; em 30 dias, os 30 de antes.
    private var reference: Reference? {
        let mine = year.sources.firstIndex { $0.id == solo }
        func total(_ each: [Double]) -> Int { Int((mine.map { each[$0] } ?? each.reduce(0, +)).rounded()) }
        if let focus {
            let isDay = focus.count == 1
            let span = isDay ? UsageYear.length - 30..<UsageYear.length : columns[0].lowerBound..<UsageYear.length
            let usual = year.each(span).map { Double($0) / Double(isDay ? 30 : columns.count) }
            return Reference(each: usual, text: isDay ? LF("Num dia comum: %@", words.short(total(usual))) : LF("Numa semana comum: %@", words.short(total(usual))))
        }
        guard period == .month else { return nil }
        let before = year.each(UsageYear.length - 60..<UsageYear.length - 30).map(Double.init)
        return before.reduce(0, +) > 0 ? Reference(each: before, text: LF("30 dias antes: %@", words.short(total(before)))) : nil
    }

    private func segments(_ each: [Double], width: CGFloat) -> some View {
        let total = max(1, each.reduce(0, +)), used = each.indices.filter { each[$0] > 0 }, gaps = CGFloat(max(0, used.count - 1)) * 3
        return HStack(spacing: 0) {
            ForEach(Array(year.sources.enumerated()), id: \.element.id) { index, source in
                let part = each[index] / total, w = max(0, (width - gaps) * part), spent = words.short(Int(each[index]))
                Button { solo = solo == source.id ? nil : source.id } label: { segment(source, part, w) }
                    .buttonStyle(.plain)
                    .frame(width: w, alignment: .leading)
                    .clipped()
                    .padding(.trailing, part > 0 && index != used.last ? 3 : 0)
                    .opacity(isLit(source) ? 1 : 0.28)
                    .help("\(source.name): \(spent)")
                    .accessibilityLabel("\(source.name), \(spent)")
                    .accessibilityHint(solo == source.id ? L("Ver todos") : L("Ver só este"))
                    .accessibilityHidden(part == 0)
            }
        }
    }

    private func segment(_ source: UsageYear.Source, _ part: Double, _ width: CGFloat) -> some View {
        let tone = tone(source), isNarrow = width < zoom(104)
        return VStack(alignment: .leading, spacing: zoom(5)) {
            HStack(spacing: zoom(isNarrow ? 6 : 9)) {
                if width >= zoom(19) { MarkView(mark: source.mark, size: isNarrow ? 17 : 21, color: Color(usage: tone.mark)) }
                if width >= zoom(50) {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(verbatim: "\(Int((part * 100).rounded()))").okNumber(isNarrow ? 17 : 26)
                        Text(verbatim: "%").okNumber(isNarrow ? 12 : 16).foregroundStyle(ok.ink2)
                    }
                    .fixedSize()
                }
            }
            .frame(height: zoom(34), alignment: .leading)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(LinearGradient(colors: [Color(usage: tone.strong), Color(usage: tone.strong.mixed(0.6, with: tone.deep))], startPoint: .top, endPoint: .bottom))
                .frame(height: zoom(18))
        }
        .contentShape(Rectangle())
    }
}

private extension UsageYear.Source {
    var mark: ProviderMark { AccountID.kind(of: id).map(ProviderMark.init(kind:)) ?? .attention }
}

/// Uma barra fina em pedaços, sem legenda: quem a usa já disse de quem é cada cor.
private struct ThinBar: View {
    struct Part {
        let color: Color
        let value: Double
    }

    let parts: [Part]
    var height: CGFloat = 4
    var gap: CGFloat = 3
    var radius: CGFloat = 1.5

    @Environment(\.zoom) private var zoom

    var body: some View {
        GeometryReader { proxy in
            let used = parts.filter { $0.value > 0 }, total = max(1, used.reduce(0) { $0 + $1.value })
            HStack(spacing: gap) {
                ForEach(used.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: radius).fill(used[index].color)
                        .frame(width: max(0, (proxy.size.width - CGFloat(used.count - 1) * gap) * used[index].value / total))
                }
            }
        }
        .frame(height: zoom(height))
        .accessibilityHidden(true)
    }
}

// MARK: - Uma faixa por fonte

/// A mesma régua para todas: cada faixa tem a altura do seu maior dia.
private struct UsageLanes: View {
    private static let nameWidth: CGFloat = 176
    private static let shortest: CGFloat = 34
    private static let gap: CGFloat = 14
    private static let axis: CGFloat = 26

    @ObservedObject var appModel: AppModel
    let year: UsageYear
    let words: UsageWords
    let period: UsageYear.Period
    let columns: [Range<Int>]
    let focus: Range<Int>?
    @Binding var solo: String?
    let hover: (Range<Int>?) -> Void
    let pick: (Range<Int>) -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let table = year.sources.map { source in columns.map { source.days[$0].reduce(0, +) } }
        let peaks = table.map { Double($0.max() ?? 0) }, scale = Self.scale(peaks, zoom), at = selected
        let heights = peaks.map { max(zoom(Self.shortest), $0 * scale) }, gap = zoom(Self.gap), axisHeight = zoom(Self.axis)
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: gap) {
                ForEach(Array(year.sources.enumerated()), id: \.element.id) { index, source in
                    name(source, year.tokens(focus ?? columns[0].lowerBound..<UsageYear.length, of: source.id))
                        .frame(height: heights[index], alignment: .bottomLeading)
                }
            }
            .frame(width: zoom(Self.nameWidth), alignment: .leading)
            GeometryReader { proxy in
                let step = proxy.size.width / CGFloat(columns.count)
                ZStack(alignment: .topLeading) {
                    if let at {
                        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4).fill(ok.track)
                            .frame(width: step, height: proxy.size.height - axisHeight + zoom(10))
                            .offset(x: CGFloat(at) * step, y: zoom(-10))
                    }
                    VStack(spacing: gap) {
                        ForEach(Array(year.sources.enumerated()), id: \.element.id) { index, source in
                            lane(source, table[index], peaks[index], scale, at, step)
                                .frame(height: heights[index])
                                .opacity(solo == nil || solo == source.id ? 1 : 0.32)
                        }
                    }
                    axis(at, step).offset(y: proxy.size.height - axisHeight)
                    Color.clear.contentShape(Rectangle())
                        .onContinuousHover { phase in
                            if case .active(let point) = phase { hover(columns[index(point.x, step)]) } else { hover(nil) }
                        }
                        .gesture(SpatialTapGesture().onEnded { pick(columns[index($0.location.x, step)]) })
                        .accessibilityElement()
                        .accessibilityLabel(L("Tokens por dia"))
                        .accessibilityValue(at.map { spoken($0, table) } ?? "")
                        .accessibilityAdjustableAction { direction in
                            let next = (at ?? columns.count) + (direction == .increment ? 1 : -1)
                            if columns.indices.contains(next) { pick(columns[next]) }
                        }
                }
            }
        }
        .frame(height: heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * gap + axisHeight)
    }

    private func index(_ x: CGFloat, _ step: CGFloat) -> Int { min(columns.count - 1, max(0, Int(x / max(1, step)))) }

    /// A coluna do dia escolhido, se ele aparece neste período.
    private var selected: Int? {
        guard let focus else { return nil }
        return columns.firstIndex { $0.lowerBound <= focus.lowerBound && focus.upperBound <= $0.upperBound }
    }

    /// Pontos por token: o maior que ainda cabe na altura da tela.
    static func scale(_ peaks: [Double], _ zoom: Zoom) -> Double {
        guard let top = peaks.max(), top > 0 else { return 0 }
        let room = max(194, Double(peaks.count) * 40) * zoom.factor, least = Double(zoom(shortest))
        var low = 0.0, high = 400 * zoom.factor / top
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if peaks.reduce(0, { $0 + max(least, $1 * middle) }) > room { high = middle } else { low = middle }
        }
        return low
    }

    private func name(_ source: UsageYear.Source, _ tokens: Int) -> some View {
        let isOn = solo == source.id
        return Button { solo = isOn ? nil : source.id } label: {
            HStack(spacing: zoom(11)) {
                MarkView(mark: source.mark, size: 20, color: appModel.tone(source.id, ok).mark)
                VStack(alignment: .leading, spacing: 0) {
                    Text(source.name).font(OkFont.text(13.5, 560)).inOneLine()
                    Text(tokens == 0 ? L("nada") : words.short(tokens)).font(OkFont.text(12.5)).foregroundStyle(ok.ink2).lineLimit(1)
                }
            }
            .padding(.leading, zoom(10))
            .padding(.trailing, zoom(13))
            .frame(height: zoom(40))
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(isOn ? ok.raise : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: zoom(-10), y: zoom(3))
        .opacity(solo == nil || isOn ? 1 : 0.32)
        .accessibilityHint(isOn ? L("Ver todos") : L("Ver só este"))
    }

    private func lane(_ source: UsageYear.Source, _ values: [Int], _ peak: Double, _ scale: Double, _ at: Int?, _ step: CGFloat) -> some View {
        let tone = appModel.accountTone(source.id, dark: ok.isDark), width = min(zoom(22), step * (columns.count > 40 ? 0.56 : columns.count > 20 ? 0.4 : 0.3))
        // O número fica no dia escolhido; sem escolha, no maior.
        let labelled = at ?? values.indices.max { values[$0] < values[$1] || (values[$0] == values[$1] && $0 > $1) } ?? 0
        return ZStack(alignment: .bottomLeading) {
            Canvas { context, size in
                for (index, value) in values.enumerated() where value > 0 {
                    // Quanto maior o dia, mais viva a barra.
                    let share = Double(value) / max(1, peak), height = max(2, Double(value) * scale)
                    let color = at == index ? tone.strong : tone.strong.mixed(0.22 + 0.78 * share, with: tone.deep)
                    let rect = CGRect(x: (CGFloat(index) + 0.5) * step - width / 2, y: size.height - 1 - height, width: width, height: height)
                    context.fill(UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2).path(in: rect),
                                 with: .color(Color(usage: color).opacity(at == nil || at == index ? 1 : 0.4)))
                }
            }
            ok.line.frame(height: 1)
            if values[labelled] > 0, focus == nil || at != nil {
                Text(words.short(values[labelled])).font(OkFont.text(11.5, 590)).fixedSize()
                    .alignmentGuide(.leading) { d in
                        // Na ponta direita o texto fica para dentro.
                        let center = (CGFloat(labelled) + 0.5) * step
                        return (CGFloat(labelled) + 0.5) / CGFloat(columns.count) > 0.97 ? d.width - zoom(11) - center : d.width / 2 - center
                    }
                    .offset(y: -(Double(values[labelled]) * scale + zoom(4)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .accessibilityHidden(true)
    }

    private func axis(_ at: Int?, _ step: CGFloat) -> some View {
        let labels = words.axis(columns, period), near = (period == .month ? 0.06 : 0.08) * CGFloat(columns.count)
        return ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(labels.sorted { $0.key < $1.key }, id: \.key) { index, label in
                Text(label).font(OkFont.text(12)).foregroundStyle(ok.ink2).fixedSize()
                    .position(x: (CGFloat(index) + 0.5) * step, y: zoom(15))
                    .opacity(at.map { abs(CGFloat($0 - index)) < near } == true ? 0 : 1)
            }
            if let at, let focus {
                let place = (CGFloat(at) + 0.5) / CGFloat(columns.count)
                Text(words.label(focus)).font(OkFont.text(12, 580)).fixedSize()
                    .padding(.horizontal, zoom(8))
                    .frame(height: zoom(21))
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ok.raise2))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(ok.edge, lineWidth: 0.5))
                    .alignmentGuide(.leading) { d in
                        let center = (CGFloat(at) + 0.5) * step
                        return (place < 0.05 ? zoom(22) : place > 0.95 ? d.width - zoom(22) : d.width / 2) - center
                    }
                    .offset(y: zoom(3))
            }
        }
        .frame(height: zoom(Self.axis))
        .accessibilityHidden(true)
    }

    private func spoken(_ at: Int, _ table: [[Int]]) -> String {
        let parts = zip(year.sources, table).filter { $1[at] > 0 }.map { "\($0.name) \(words.short($1[at]))" }
        return ([words.label(columns[at])] + parts).joined(separator: ", ")
    }
}

// MARK: - O ano, um quadrado por dia

/// A cor diz quem mais gastou no dia; o brilho diz quanto.
private struct UsageCalendar: View {
    private static let side: CGFloat = 30

    @ObservedObject var appModel: AppModel
    let year: UsageYear
    let words: UsageWords
    let focus: Range<Int>?
    @Binding var pin: Range<Int>?
    let hovered: UsageBoard.Hover?
    let one: UsageYear.Source?
    let hover: (Int?) -> Void
    let pick: (Range<Int>) -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @FocusState private var isFocused: Bool

    var body: some View {
        let days = year.days(of: one?.id), best = year.biggest(5, of: one?.id)
        VStack(alignment: .leading, spacing: zoom(24)) {
            HStack(alignment: .firstTextBaseline, spacing: zoom(18)) {
                Text(best.first.map { words.biggestDay($0, of: one?.name) } ?? "").okTitle(18).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(words.streak(year.streak(of: one?.id))).foregroundStyle(ok.ink2).fixedSize()
                HStack(spacing: zoom(4)) {
                    Text(L("menos")).padding(.trailing, zoom(3))
                    ForEach([0, 13, 30, 55, 100], id: \.self) { level in
                        RoundedRectangle(cornerRadius: 2.5).fill(level == 0 ? ok.well : ok.ink.opacity(Double(level) / 100)).frame(width: zoom(11), height: zoom(11))
                    }
                    Text(L("mais")).padding(.leading, zoom(3))
                }
                .foregroundStyle(ok.ink2)
                .fixedSize()
                .accessibilityHidden(true)
            }
            .font(OkFont.text(12.5))
            grid(days, best)
        }
    }

    private func grid(_ days: [Int], _ best: [Int]) -> some View {
        VStack(alignment: .leading, spacing: zoom(4)) {
            HStack(spacing: 0) {
                GeometryReader { proxy in
                    ForEach([1, 3, 5], id: \.self) { row in
                        Text(words.rowName(row)).font(OkFont.text(11.5)).foregroundStyle(ok.ink3).fixedSize()
                            .frame(maxHeight: .infinity)
                            .frame(height: zoom(14))
                            .offset(y: (CGFloat(row) + 0.5) / 7 * proxy.size.height - zoom(14) / 2)
                    }
                }
                .frame(width: zoom(Self.side))
                .accessibilityHidden(true)
                cells(days, best)
            }
            months.padding(.leading, zoom(Self.side))
        }
    }

    private func cells(_ days: [Int], _ best: [Int]) -> some View {
        let colors = days.indices.map { day in color(day, days[day], Double(best.first.map { days[$0] } ?? 1)) }
        let single = focus.flatMap { $0.count == 1 ? $0.lowerBound : nil }, ring = focus == nil ? best.first : single
        // A etiqueta segue o mouse aqui dentro; sem ele, fica no dia escolhido ou no maior.
        let tip = hovered == nil ? (pin.flatMap { $0.count == 1 ? $0.lowerBound : nil } ?? best.first) : hovered?.onCalendar == true ? hovered?.span.lowerBound : nil
        return YearCells(colors: colors, lead: year.lead, best: best, lit: focus.flatMap { $0.count > 1 ? $0 : nil }, zoom: zoom)
            .equatable()
            .aspectRatio(53.0 / 7.0, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    let size = CGSize(width: proxy.size.width / 53, height: proxy.size.height / 7)
                    Color.clear.contentShape(Rectangle())
                        .onContinuousHover { phase in
                            if case .active(let point) = phase { hover(day(at: point, size)) } else { hover(nil) }
                        }
                        .gesture(SpatialTapGesture().onEnded { tap in
                            isFocused = true
                            if let day = day(at: tap.location, size) { pick(day..<day + 1) }
                        })
                    if let ring {
                        let cell = year.cell(ring)
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous).strokeBorder(ok.ink, lineWidth: 1.5)
                            .frame(width: size.width + 2, height: size.height + 2)
                            .offset(x: CGFloat(cell.column) * size.width - 1, y: CGFloat(cell.row) * size.height - 1)
                            .allowsHitTesting(false)
                    }
                    if let tip { DayTip(date: words.date(tip), tokens: days[tip], words: words, parts: parts(tip)).placed(at: tip, year, size, zoom) }
                }
            }
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            .onMoveCommand(perform: move)
            .onExitCommand { pin = nil }
            .accessibilityElement()
            .accessibilityLabel(L("O ano, um quadrado por dia"))
            .accessibilityValue(tip.map { "\(words.date($0)), \(words.short(days[$0]))" } ?? "")
            .accessibilityAdjustableAction { step(by: $0 == .increment ? 1 : -1) }
    }

    private var months: some View {
        GeometryReader { proxy in
            ForEach(year.whole.filter { year.calendar.component(.day, from: year.date($0)) == 1 }, id: \.self) { day in
                Text(words.moment.month(year.date(day))).font(OkFont.text(11.5)).foregroundStyle(ok.ink3).fixedSize()
                    .offset(x: CGFloat(year.cell(day).column) / 53 * proxy.size.width + 2)
            }
        }
        .frame(height: zoom(16))
        .accessibilityHidden(true)
    }

    private func color(_ day: Int, _ tokens: Int, _ top: Double) -> Color {
        guard tokens > 0, let source = one ?? year.leader(day) else { return ok.well }
        let tone = appModel.accountTone(source.id, dark: ok.isDark), u = pow(Double(tokens) / max(1, top), 0.74)
        if u < 0.45 { return Color(usage: tone.deep.mixed(0.27 + u * 1.62, with: ok.page)) }
        if u < 0.94 { return Color(usage: tone.strong.mixed((u - 0.45) * 2.04, with: tone.deep)) }
        return Color(usage: tone.strong.mixed(0.86, with: ok.bright))
    }

    private func parts(_ day: Int) -> [ThinBar.Part] {
        year.sources.filter { one == nil || one?.id == $0.id }.map { .init(color: appModel.tone($0.id, ok).strong, value: Double($0.days[day])) }
    }

    private func day(at point: CGPoint, _ size: CGSize) -> Int? {
        year.day(column: Int((point.x / size.width).rounded(.down)), row: Int((point.y / size.height).rounded(.down)))
    }

    private func move(_ direction: MoveCommandDirection) {
        switch direction {
        case .left: step(by: -7)
        case .right: step(by: 7)
        case .up: step(by: -1)
        case .down: step(by: 1)
        @unknown default: break
        }
    }

    private func step(by days: Int) {
        let from = pin.flatMap { $0.count == 1 ? $0.lowerBound : nil } ?? year.biggest(1, of: one?.id).first ?? year.today
        let next = min(year.today, max(0, from + days))
        pin = next..<next + 1
    }
}

/// Os quadrados. Fica à parte para não ser desenhado de novo a cada movimento do mouse.
private struct YearCells: View, Equatable {
    let colors: [Color]
    let lead: Int
    let best: [Int]
    /// Com uma semana escolhida, os outros dias apagam.
    let lit: Range<Int>?
    let zoom: Zoom

    var body: some View {
        Canvas { context, size in
            let w = size.width / 53, h = size.height / 7
            for (day, color) in colors.enumerated() {
                let rect = CGRect(x: CGFloat((day + lead) / 7) * w, y: CGFloat((day + lead) % 7) * h, width: w, height: h).insetBy(dx: 1.6, dy: 1.6)
                context.fill(RoundedRectangle(cornerRadius: 3, style: .continuous).path(in: rect),
                             with: .color(color.opacity(lit.map { $0.contains(day) } ?? true ? 1 : 0.25)))
                if w > zoom(15), let rank = best.firstIndex(of: day) {
                    context.draw(Text(verbatim: "\(rank + 1)").font(OkFont.text(10.5, 700).at(zoom)).foregroundStyle(Color(hex: 0x14161A)), at: CGPoint(x: rect.midX, y: rect.midY))
                }
            }
        }
    }
}

/// O dia debaixo do mouse: quando, quanto e de quem.
private struct DayTip: View {
    let date: String
    let tokens: Int
    let words: UsageWords
    let parts: [ThinBar.Part]

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(5)) {
            HStack(spacing: zoom(14)) {
                Text(date).foregroundStyle(ok.ink2)
                Spacer(minLength: 0)
                Text(tokens == 0 ? L("sem uso") : words.short(tokens)).font(OkFont.text(12, 600))
            }
            .font(OkFont.text(12))
            .fixedSize()
            if parts.filter({ $0.value > 0 }).count > 1 { ThinBar(parts: parts, height: 3, gap: 1.5, radius: 1) }
        }
        .fixedSize()
        .padding(.horizontal, zoom(9))
        .padding(.top, zoom(5))
        .padding(.bottom, zoom(6))
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(ok.tip).shadow(color: .black.opacity(0.3), radius: 10, y: 6))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(ok.edge, lineWidth: 0.5))
        .accessibilityHidden(true)
    }

    /// Em cima do quadrado do dia, para dentro nas pontas.
    func placed(at day: Int, _ year: UsageYear, _ size: CGSize, _ zoom: Zoom) -> some View {
        let cell = year.cell(day), center = (CGFloat(cell.column) + 0.5) * size.width, place = (CGFloat(cell.column) + 0.5) / 53
        return ZStack(alignment: .bottomLeading) {
            Color.clear
            alignmentGuide(.leading) { d in (place < 0.08 ? zoom(16) : place > 0.92 ? d.width - zoom(16) : d.width / 2) - center }
        }
        .frame(height: 0, alignment: .bottomLeading)
        .offset(y: (CGFloat(cell.row) + 0.5) * size.height - zoom(14))
        .allowsHitTesting(false)
    }
}

// MARK: - Retratos

/// Quatro respostas curtas: o dia da semana, os maiores dias, o preço e os modelos.
private struct UsagePortraits: View {
    @ObservedObject var appModel: AppModel
    let year: UsageYear
    let words: UsageWords
    let span: Range<Int>
    let pin: Range<Int>?
    let one: UsageYear.Source?
    let hover: (Int?) -> Void
    let pick: (Range<Int>) -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: zoom(34)) { portraits }
            LazyVGrid(columns: [GridItem(.flexible(minimum: zoom(214)), spacing: zoom(34), alignment: .top), GridItem(.flexible(minimum: zoom(214)), alignment: .top)], spacing: zoom(24)) { portraits }
        }
    }

    @ViewBuilder
    private var portraits: some View {
        week.frame(minWidth: zoom(214), maxWidth: .infinity, alignment: .topLeading)
        biggest.frame(minWidth: zoom(214), maxWidth: .infinity, alignment: .topLeading)
        let paid = year.sources.filter { ($0.cost?.amountUSD ?? 0) > 0 && (one == nil || one?.id == $0.id) }
        if !paid.isEmpty { cost(paid).frame(minWidth: zoom(214), maxWidth: .infinity, alignment: .topLeading) }
        if let source = one ?? year.sources.first(where: { !$0.models.isEmpty }) {
            let models = year.models(span, of: source.id)
            if !models.isEmpty {
                self.models(source, models).frame(minWidth: zoom(214), maxWidth: .infinity, alignment: .topLeading)
            } else if one != nil {
                usual(source).frame(minWidth: zoom(214), maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).okTitle(14.5).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }

    private var week: some View {
        let averages = year.weekdays(span, of: one?.id), top = averages.max() ?? 0, best = averages.firstIndex(of: top) ?? 0
        return VStack(alignment: .leading, spacing: zoom(10)) {
            title(words.strongest(best, of: one?.name))
            HStack(alignment: .bottom, spacing: zoom(4)) {
                ForEach(0..<7, id: \.self) { day in
                    VStack(spacing: 0) {
                        Text(day == best ? words.short(Int(averages[day])) : " ").font(OkFont.text(11.5, 590)).fixedSize()
                        UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2)
                            .fill(day == best ? one.map { appModel.tone($0.id, ok).strong } ?? ok.ink : ok.pick2)
                            .frame(width: zoom(13), height: max(3, averages[day] / max(1, top) * zoom(58)))
                        Text(words.weekdayName(day)).font(OkFont.text(11.5, day == best ? 600 : 400)).foregroundStyle(day == best ? ok.ink : ok.ink2)
                            .fixedSize().padding(.top, zoom(5))
                    }
                    .frame(maxWidth: zoom(34))
                    .help(LF("%@: %@ por dia", words.weekdayName(day, long: true), words.short(Int(averages[day]))))
                }
            }
            .frame(height: zoom(92), alignment: .bottom)
            .accessibilityElement()
            .accessibilityLabel((0..<7).map { "\(words.weekdayName($0, long: true)): \(words.short(Int(averages[$0])))" }.joined(separator: ", "))
        }
    }

    private var biggest: some View {
        let days = year.days(of: one?.id), best = year.biggest(5, of: one?.id), top = Double(best.first.map { days[$0] } ?? 1)
        let dateWidth = TopDay.dateWidth(best.map(words.date), zoom)
        return VStack(alignment: .leading, spacing: zoom(9)) {
            title(one.map { LF("Os maiores dias do %@.", $0.name) } ?? L("Os cinco maiores dias."))
            VStack(spacing: 0) {
                ForEach(Array(best.enumerated()), id: \.element) { rank, day in
                    TopDay(rank: rank + 1, date: words.date(day), dateWidth: dateWidth, tokens: words.short(days[day]), share: Double(days[day]) / max(1, top), isOn: pin == day..<day + 1,
                           parts: year.sources.filter { one == nil || one?.id == $0.id }.map { .init(color: appModel.tone($0.id, ok).strong, value: Double($0.days[day])) },
                           hover: { hover($0 ? day : nil) }, pick: { pick(day..<day + 1) })
                }
            }
            .padding(.horizontal, zoom(-7))
        }
    }

    private func cost(_ paid: [UsageYear.Source]) -> some View {
        let total = paid.reduce(Decimal(0)) { $0 + ($1.cost?.amountUSD ?? 0) }
        // O gasto do Cursor é o do ciclo de cobrança dele, e não o dos últimos 30 dias.
        let cycles = paid.filter { $0.cost?.period == .billingCycle }.map(\.name)
        return VStack(alignment: .leading, spacing: 0) {
            title(LF("Pagando por uso, seriam %@.", MoneyText.short(total)))
            ThinBar(parts: paid.map { .init(color: appModel.tone($0.id, ok).strong, value: (($0.cost?.amountUSD ?? 0) as NSDecimalNumber).doubleValue) }, height: 10, gap: 2, radius: 2)
                .padding(.top, zoom(14))
            FlowRow(spacing: zoom(12), lineSpacing: zoom(5)) {
                ForEach(paid) { source in
                    HStack(spacing: zoom(5)) {
                        MarkView(mark: source.mark, size: 13, color: appModel.tone(source.id, ok).mark)
                        Text(MoneyText.short(source.cost?.amountUSD ?? 0)).font(OkFont.text(12.5, 550))
                    }
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(source.name), \(MoneyText.short(source.cost?.amountUSD ?? 0))")
                }
            }
            .padding(.top, zoom(10))
            Text(cycles.isEmpty ? L("Preço de API em 30 dias, só de quem informa.")
                 : cycles.count == paid.count ? L("O que o provedor mediu no ciclo atual.") : LF("Preço de API em 30 dias, só de quem informa. No %@, o ciclo atual.", AppLanguage.current.list(cycles)))
                .font(OkFont.text(12.5)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true).padding(.top, zoom(8))
        }
    }

    private func models(_ source: UsageYear.Source, _ models: [(name: String, tokens: Int)]) -> some View {
        let total = Double(models.reduce(0) { $0 + $1.tokens }), tone = appModel.accountTone(source.id, dark: ok.isDark)
        func percent(_ tokens: Int) -> Int { Int((Double(tokens) / max(1, total) * 100).rounded()) }
        // Do mais usado ao menos, a mesma cor cada vez mais fraca.
        func color(_ index: Int) -> Color { Color(usage: tone.strong.mixed([1, 0.48, 0.12][min(index, 2)], with: tone.deep)) }
        return VStack(alignment: .leading, spacing: 0) {
            title(LF("%d%% do %@ foi %@.", percent(models[0].tokens), source.name, models[0].name))
            ThinBar(parts: models.enumerated().map { .init(color: color($0), value: Double($1.tokens)) }, height: 10, gap: 2, radius: 2).padding(.top, zoom(14))
            FlowRow(spacing: zoom(12), lineSpacing: zoom(5)) {
                ForEach(models.prefix(5), id: \.name) { model in
                    HStack(spacing: zoom(4)) {
                        Text(model.name).font(OkFont.text(12.5, 570))
                        Text(verbatim: percent(model.tokens) == 0 ? "<1%" : "\(percent(model.tokens))%").font(OkFont.text(12.5)).foregroundStyle(ok.ink2)
                    }
                    .fixedSize()
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, zoom(10))
        }
    }

    private func usual(_ source: UsageYear.Source) -> some View {
        let mean = Double(year.tokens(UsageYear.length - 30..<UsageYear.length, of: source.id)) / 30, top = Double(source.days.max() ?? 1), tone = appModel.tone(source.id, ok)
        return VStack(alignment: .leading, spacing: 0) {
            title(LF("Num dia comum, %@.", words.short(Int(mean))))
            GeometryReader { proxy in
                RoundedRectangle(cornerRadius: 3).fill(tone.strong).frame(width: max(2, proxy.size.width * mean / max(1, top)))
            }
            .frame(height: zoom(10)).padding(.top, zoom(14))
            RoundedRectangle(cornerRadius: 2).fill(tone.deep).frame(height: zoom(5)).padding(.top, zoom(4))
            Text(LF("O recorde, no mesmo traço, foi %@.", words.short(Int(top)))).font(OkFont.text(12.5)).foregroundStyle(ok.ink2)
                .fixedSize(horizontal: false, vertical: true).padding(.top, zoom(9))
        }
    }
}

struct TopDay: View {
    let rank: Int
    let date: String
    let dateWidth: CGFloat
    let tokens: String
    let share: Double
    let isOn: Bool
    fileprivate let parts: [ThinBar.Part]
    let hover: (Bool) -> Void
    let pick: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var isHovering = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: zoom(8)) {
                Text(verbatim: "\(rank)").foregroundStyle(ok.ink3).frame(width: zoom(10), alignment: .leading)
                Text(date).fixedSize().frame(width: dateWidth, alignment: .leading)
                GeometryReader { proxy in
                    ThinBar(parts: parts, height: 5, gap: 1.5).frame(width: proxy.size.width * share).frame(maxHeight: .infinity)
                }
                Text(tokens).font(OkFont.text(12.5, 570)).fixedSize().frame(width: zoom(46), alignment: .trailing)
            }
            .font(OkFont.text(12.5))
            .padding(.horizontal, zoom(7))
            .frame(height: zoom(19))
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(isHovering || isOn ? ok.track : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover {
            isHovering = $0
            hover($0)
        }
        .accessibilityLabel("\(date), \(tokens)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// "dom, 30 de ago" é mais larga que o lugar de sempre.
    static func dateWidth(_ dates: [String], _ zoom: Zoom = Zoom()) -> CGFloat { dates.reduce(zoom(84)) { max($0, OkFont.width(of: $1, 12.5, zoom)) } }
}
