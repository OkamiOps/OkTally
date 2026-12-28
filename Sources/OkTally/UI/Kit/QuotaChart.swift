import SwiftUI

/// O pedaço de tempo que um gráfico mostra, em horas a partir de agora.
struct ChartDomain: Equatable {
    let from: Double
    let to: Double

    func fraction(_ hours: Double) -> CGFloat { CGFloat((min(to, max(from, hours)) - from) / (to - from)) }
    func hours(at fraction: CGFloat) -> Double { from + Double(fraction) * (to - from) }

    /// Sete dias a partir da meia-noite de hoje; numa cota curta, o ciclo dela.
    static func menu(_ quota: Quota?, _ moment: Moment) -> ChartDomain {
        if let quota, quota.span.isShort { return ChartDomain(from: -quota.course.cycle * 0.4, to: quota.course.cycle) }
        let midnight = moment.calendar.startOfDay(for: moment.now).timeIntervalSince(moment.now) / 3600
        return ChartDomain(from: midnight, to: midnight + 168)
    }

    /// O começo de cada dia (ou de cada hora) dentro do período.
    struct Tick: Equatable, Identifiable {
        let hours: Double
        /// O meio do trecho, onde vai o nome.
        let middle: Double
        let label: String
        var id: Double { hours }
    }

    func days(_ moment: Moment, long: Bool = false) -> [Tick] {
        let calendar = moment.calendar
        var ticks: [Tick] = [], day = calendar.startOfDay(for: moment.date(from + 0.01))
        while true {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            let start = day.timeIntervalSince(moment.now) / 3600, end = next.timeIntervalSince(moment.now) / 3600
            if start >= to - 0.5 { break }
            let distance = moment.dayDistance(day)
            let label = distance == 0 ? moment.language.text("hoje") : distance == -1 ? moment.language.text("ontem") : moment.weekday(day, long: long)
            ticks.append(Tick(hours: start, middle: (max(start, from) + min(end, to)) / 2, label: label))
            day = next
        }
        return ticks
    }

    /// Para um mês inteiro: uma marca a cada cinco dias, com o dia do mês.
    func dates(_ moment: Moment, every step: Int = 5) -> [Tick] {
        days(moment).enumerated().filter { $0.offset % step == 2 }.map { _, tick in
            Tick(hours: tick.hours, middle: tick.hours, label: moment.calendarDay(moment.date(tick.hours + 1), weekday: false))
        }
    }

    /// As horas cheias, para uma sessão.
    func hourTicks(_ moment: Moment) -> [Tick] {
        let step = to - from > 12 ? 4 : 1
        guard var hour = moment.calendar.dateInterval(of: .hour, for: moment.date(from))?.end else { return [] }
        var ticks: [Tick] = []
        while true {
            let h = hour.timeIntervalSince(moment.now) / 3600
            if h > to - 0.2 { break }
            if step == 1 || moment.calendar.component(.hour, from: hour) % step == 0 {
                ticks.append(Tick(hours: h, middle: h, label: moment.hour(hour)))
            }
            hour = hour.addingTimeInterval(3600)
        }
        return ticks
    }
}

/// A cota no tempo: linha cheia é o que já foi, tracejado é para onde vai, poste é a renovação,
/// riscado é o tempo sem cota.
struct QuotaChart: View {
    enum Style {
        /// O do menu: faixa em cima para as horas de acabar e renovar.
        case full
        /// Uma linha do Horizonte.
        case row

        var flagHeight: CGFloat { self == .full ? 24 : 0 }
        var lineWidth: CGFloat { self == .full ? 1.75 : 1.5 }
        /// Uma folga para a linha dos 100% não sair cortada pela borda.
        var headroom: CGFloat { self == .full ? 0 : 2.5 }
    }

    let quota: Quota
    let tone: ToneInk
    let domain: ChartDomain
    let ticks: [ChartDomain.Tick]
    let moment: Moment
    /// O relógio do gráfico, em horas a partir de agora.
    var time: Double = 0
    var style: Style = .full
    /// Sem confiança na leitura, só o que já foi.
    var showsForecast = true

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        Canvas { context, size in draw(&context, size) }
            .accessibilityElement()
            .accessibilityLabel(quota.title)
            .accessibilityValue(LF("Restam %d%%", Int(quota.course.at(time).left.rounded())))
    }

    private var course: QuotaCourse { quota.course }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let top = zoom(style.flagHeight), plot = CGRect(x: 0, y: top, width: size.width, height: size.height - top)
        func x(_ hours: Double) -> CGFloat { domain.fraction(hours) * plot.width }
        func y(_ left: Double) -> CGFloat { plot.maxY - CGFloat(min(100, max(0, left)) / 100) * (plot.height - style.headroom) }

        // Grade
        if style == .full {
            for part in [0, 0.5] { context.fill(Path(CGRect(x: 0, y: plot.minY + plot.height * part, width: plot.width, height: 1)), with: .color(ok.grid)) }
        }
        for tick in ticks where tick.hours > domain.from { context.fill(Path(CGRect(x: x(tick.hours), y: plot.minY, width: 1, height: plot.height)), with: .color(ok.grid)) }

        let end = showsForecast ? course.endsAt : nil, reset = course.reset
        // Até onde vai a previsão deste ciclo.
        let stop = min(domain.to, end ?? reset ?? domain.to)
        func value(_ hours: Double) -> Double { max(0, course.left - (course.pace ?? 0) * hours / 24) }

        // Os próximos ciclos
        var nextLine = Path()
        if let reset, reset < domain.to, showsForecast {
            var start = reset, area = Path()
            while start < domain.to {
                let finish = min(domain.to, start + course.cycle), low = 100 - course.usualPace * (finish - start) / 24
                area.move(to: CGPoint(x: x(start), y: plot.maxY))
                area.addLine(to: CGPoint(x: x(start), y: y(100)))
                area.addLine(to: CGPoint(x: x(finish), y: y(low)))
                area.addLine(to: CGPoint(x: x(finish), y: plot.maxY))
                nextLine.move(to: CGPoint(x: x(start), y: y(100) + 0.6))
                nextLine.addLine(to: CGPoint(x: x(finish), y: y(low) + 0.6))
                start += course.cycle
            }
            context.fill(area, with: .color(tone.strong.opacity(0.075)))
        }

        // O que já foi
        let past = quota.past(from: domain.from)
        if past.count > 1 {
            var line = Path()
            line.addLines(past.map { CGPoint(x: x($0.hours), y: min(plot.maxY - 0.8, max(plot.minY + 0.8, y($0.left)))) })
            var area = line
            area.addLine(to: CGPoint(x: x(past[past.count - 1].hours), y: plot.maxY))
            area.addLine(to: CGPoint(x: x(past[0].hours), y: plot.maxY))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(Gradient(colors: [tone.strong.opacity(0.26), tone.strong.opacity(0.03)]),
                                                     startPoint: CGPoint(x: 0, y: plot.minY), endPoint: CGPoint(x: 0, y: plot.maxY)))
            context.stroke(line, with: .color(tone.strong), style: StrokeStyle(lineWidth: style.lineWidth, lineJoin: .round))
        }

        // O que ainda vai ser usado e o que sobra
        let keep = end == nil && course.spare >= 1 ? course.spare : 0
        if showsForecast {
            var wedge = Path()
            wedge.move(to: CGPoint(x: x(0), y: y(course.left)))
            wedge.addLine(to: CGPoint(x: x(stop), y: y(value(stop))))
            wedge.addLine(to: CGPoint(x: x(stop), y: plot.maxY))
            wedge.addLine(to: CGPoint(x: x(0), y: plot.maxY))
            wedge.closeSubpath()
            if course.pace != nil {
                context.fill(wedge, with: .linearGradient(Gradient(colors: [tone.deep.opacity(0.88), tone.deep.opacity(0.46)]),
                                                          startPoint: CGPoint(x: 0, y: y(course.left)), endPoint: CGPoint(x: 0, y: plot.maxY)))
            }
            if keep > 0 {
                let until = min(domain.to, reset ?? domain.to), box = CGRect(x: x(0), y: y(keep), width: x(until) - x(0), height: plot.maxY - y(keep))
                context.fill(Path(box), with: .linearGradient(Gradient(colors: [tone.strong.opacity(0.66), tone.strong.opacity(0.28)]),
                                                              startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.maxY)))
                context.fill(Path(CGRect(x: box.minX, y: box.minY, width: box.width, height: 1)), with: .color(tone.strong))
            }
        }
        if let end, let reset, end < domain.to {
            Hatch.draw(&context, CGRect(x: x(end), y: plot.minY, width: x(reset) - x(end), height: plot.height), ok,
                       spacing: style == .full ? 7 : 6, strength: style == .full ? 0.62 : 0.60)
        }

        // Relógio e linhas
        context.fill(Path(CGRect(x: x(time) - 0.5, y: plot.minY, width: 1, height: plot.height)), with: .color(ok.ink.opacity(0.32)))
        context.stroke(nextLine, with: .color(tone.strong.opacity(0.5)), lineWidth: 1.25)
        if showsForecast, course.pace != nil {
            var dash = Path()
            dash.move(to: CGPoint(x: x(0), y: y(course.left)))
            dash.addLine(to: CGPoint(x: x(stop), y: y(value(stop))))
            context.stroke(dash, with: .color(tone.dash), style: StrokeStyle(lineWidth: style.lineWidth, dash: [5, 4.5]))
        }

        if style == .full {
            drawFullLabels(context, plot, keep: keep, end: end, stop: stop, x: x, y: y, value: value)
        } else {
            drawRowLabels(context, plot, keep: keep, end: end, x: x)
        }
        drawDot(context, plot, x: x(time), y: y)
    }

    private func drawDot(_ context: GraphicsContext, _ plot: CGRect, x: CGFloat, y: (Double) -> CGFloat) {
        let left = course.at(time).left, k = zoom.factor, r: CGFloat = (style == .full ? 4.5 : 4) * k
        let center = CGPoint(x: x, y: min(plot.maxY - 7 * k, max(plot.minY + (style == .full ? 3 : 6) * k, y(left))))
        func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)) }
        context.fill(disc(r + 5 * k), with: .color(tone.strong.opacity(0.34)))
        context.fill(disc(r + 2 * k), with: .color(ok.bg))
        context.fill(disc(r), with: .color(left < 0.5 ? ok.alarmColor : Color(usage: ok.bright)))
    }

    private func text(_ string: String, _ size: CGFloat, _ weight: CGFloat, _ color: Color) -> Text {
        Text(string).font(OkFont.text(size, weight).at(zoom)).foregroundStyle(color)
    }

    private func pole(_ context: GraphicsContext, _ x: CGFloat, _ plot: CGRect, _ color: Color, from top: CGFloat = 0) {
        context.fill(Path(CGRect(x: x - 0.75, y: top, width: 1.5, height: plot.maxY - top)), with: .color(color))
    }

    // MARK: - Rótulos do menu

    private func drawFullLabels(_ context: GraphicsContext, _ plot: CGRect, keep: Double, end: Double?, stop: Double,
                                x: (Double) -> CGFloat, y: (Double) -> CGFloat, value: (Double) -> Double) {
        let axis: (Double) -> String = { hours in quota.span.isShort ? moment.clock(moment.date(hours)) : moment.onAxis(moment.date(hours)) }
        if keep > 0 {
            let right = x(min(domain.to, course.reset ?? domain.to)), left = x(0) + zoom(14), height = plot.maxY - y(keep)
            let stay = context.resolve(text(Sentences(moment).remainder(course), 14, 600, ok.ink)), box = stay.measure(in: plot.size)
            if height >= zoom(18), left + box.width + zoom(8) < right {
                context.draw(stay, at: CGPoint(x: left, y: plot.maxY - height / 2), anchor: .leading)
            }
            let spent = Int(course.left.rounded()) - Int(keep.rounded())
            let use = context.resolve(text(LF("vai usar %d%%", spent), 12, 400, ok.ink2)), useBox = use.measure(in: plot.size)
            // Só entra se couber entre a linha do que sobra e o tracejado.
            let farther = domain.hours(at: (left + useBox.width + zoom(4)) / plot.width)
            if keep >= 5, spent > 0, farther < stop, y(keep) - y(value(farther)) >= useBox.height + zoom(3) {
                context.draw(use, at: CGPoint(x: left, y: y(keep) - zoom(4)), anchor: .bottomLeading)
            }
        }

        guard let reset = course.reset, showsForecast || end == nil else { return }
        guard reset < domain.to else {
            context.draw(text(LF("renova em %@", moment.duration(reset)), 12, 580, ok.ink), at: CGPoint(x: plot.width - zoom(14), y: zoom(10)), anchor: .trailing)
            if let end, end < domain.to { drawEnd(context, plot, end, axis(end), x(end), top: 0) }
            return
        }
        pole(context, x(reset), plot, ok.ink)
        let renews = context.resolve(text(LF("renova %@", axis(reset)), 12, 580, ok.ink)), size = renews.measure(in: plot.size)
        let flips = x(reset) + zoom(8) + size.width > plot.width - zoom(4)
        context.draw(renews, at: CGPoint(x: flips ? x(reset) - zoom(8) : x(reset) + zoom(8), y: zoom(10)), anchor: flips ? .trailing : .leading)
        guard let end else { return }
        let collides = flips && x(reset) - x(end) < size.width + zoom(16)
        drawEnd(context, plot, end, axis(end), x(end), top: collides ? zoom(20) : 0)

        let gap = x(reset) - x(end)
        let duration = context.resolve(text(moment.duration(course.gap), 13, 600, ok.ink)), without = context.resolve(text(L("sem cota"), 12, 400, ok.ink2))
        let a = duration.measure(in: plot.size), b = without.measure(in: plot.size), width = max(a.width, b.width) + zoom(18)
        if gap > width + zoom(6) {
            let box = CGRect(x: x(end) + gap / 2 - width / 2, y: plot.midY - zoom(21), width: width, height: zoom(42)), shape = Path(roundedRect: box, cornerRadius: 6)
            context.fill(shape, with: .color(ok.bg))
            context.stroke(shape, with: .color(ok.edge), lineWidth: 1)
            context.draw(duration, at: CGPoint(x: box.midX, y: box.minY + zoom(13)), anchor: .center)
            context.draw(without, at: CGPoint(x: box.midX, y: box.minY + zoom(29)), anchor: .center)
        }
    }

    private func drawEnd(_ context: GraphicsContext, _ plot: CGRect, _ end: Double, _ when: String, _ x: CGFloat, top: CGFloat) {
        pole(context, x, plot, ok.alarmColor)
        let label = context.resolve(text(end <= 0 ? L("acabou") : LF("acaba %@", when), 12, 580, ok.bad)), size = label.measure(in: plot.size)
        let fits = x > size.width + zoom(16)
        context.draw(label, at: CGPoint(x: fits ? x - zoom(8) : x + zoom(8), y: zoom(10) + top), anchor: fits ? .trailing : .leading)
    }

    // MARK: - Rótulos do Horizonte

    private func drawRowLabels(_ context: GraphicsContext, _ plot: CGRect, keep: Double, end: Double?, x: (Double) -> CGFloat) {
        func tag(_ label: GraphicsContext.ResolvedText, _ box: CGRect) {
            context.fill(Path(roundedRect: box, cornerRadius: 4), with: .color(ok.bg))
            context.draw(label, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
        }
        if let end, end < domain.to { pole(context, x(end), plot, ok.alarmColor, from: plot.minY) }

        if keep > 0 {
            let right = x(min(domain.to, course.reset ?? domain.to)), height = plot.height * keep / 100
            let stay = context.resolve(text(Sentences(moment).remainder(course), 12.5, 590, ok.ink)), size = stay.measure(in: plot.size)
            if height >= zoom(16), x(0) + zoom(13) + size.width + zoom(8) < right {
                context.draw(stay, at: CGPoint(x: x(0) + zoom(13), y: plot.maxY - height / 2), anchor: .leading)
            }
        }

        guard let reset = course.reset else { return }
        if reset >= domain.to {
            let far = context.resolve(text(LF("renova em %@", moment.duration(reset)), 12, 560, ok.ink)), size = far.measure(in: plot.size)
            // Do lado em que a linha não passa.
            let isHigh = course.at(domain.to).left > 50
            tag(far, CGRect(x: plot.width - size.width - zoom(17), y: isHigh ? plot.maxY - zoom(24) : plot.minY + zoom(6), width: size.width + zoom(10), height: zoom(18)))
        }
        var start = reset
        while start < domain.to, showsForecast {
            pole(context, x(start), plot, ok.ink, from: plot.minY)
            let date = moment.date(start), isMonth = domain.to - domain.from > 300
            let label = context.resolve(text(isMonth ? moment.calendarDay(date, weekday: false) : moment.onAxis(date), 12, 560, ok.ink)), size = label.measure(in: plot.size)
            let flips = x(start) + size.width + zoom(14) > plot.width
            let box = CGRect(x: flips ? x(start) - size.width - zoom(14) : x(start) + zoom(6), y: plot.maxY - zoom(22), width: size.width + zoom(8), height: zoom(18))
            if flips, start == reset, end != nil { tag(label, box) } else { context.draw(label, at: CGPoint(x: box.midX, y: box.midY), anchor: .center) }
            start += course.cycle
        }

        guard let end, end < domain.to else { return }
        let gap = x(min(reset, domain.to)) - x(end), duration = moment.duration(course.gap)
        for words in [LF("%@ sem cota", duration), duration, L("sem cota")] {
            let label = context.resolve(text(words, 12, 570, ok.ink)), size = label.measure(in: plot.size)
            guard gap > size.width + zoom(24) else { continue }
            let box = CGRect(x: x(end) + gap / 2 - size.width / 2 - zoom(8), y: plot.midY - zoom(11), width: size.width + zoom(16), height: zoom(22)), shape = Path(roundedRect: box, cornerRadius: 5)
            context.fill(shape, with: .color(ok.bg))
            context.stroke(shape, with: .color(ok.edge), lineWidth: 1)
            context.draw(label, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
            break
        }
    }
}

/// A etiqueta que se puxa: é ela que anda no tempo. Os nomes dos dias dão lugar a ela.
struct TimeStrip: View {
    let domain: ChartDomain
    let ticks: [ChartDomain.Tick]
    let moment: Moment
    let time: Double
    let isSession: Bool
    var height: CGFloat = 22
    var size: CGFloat = 12

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var pillWidth: CGFloat = 70

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, now = domain.fraction(time) * width
            let pill = min(width - pillWidth / 2 - zoom(6), max(pillWidth / 2 + zoom(6), now)), edge = zoom(14)
            ForEach(ticks) { tick in
                // Um nome comprido some antes de encostar na etiqueta.
                let x = domain.fraction(tick.middle) * width, near = pillWidth / 2 + max(zoom(16), OkFont.width(of: tick.label, size, zoom) / 2 + zoom(6))
                Text(tick.label).font(OkFont.text(size)).foregroundStyle(ok.ink2).fixedSize()
                    .position(x: x, y: proxy.size.height / 2)
                    .opacity(abs(x - pill) < near || x < edge || x > width - edge ? 0 : 1)
            }
            HStack(spacing: zoom(6)) {
                arrow(pointsLeft: true)
                Text(label).font(OkFont.text(12, 580)).fixedSize()
                arrow(pointsLeft: false)
            }
            .foregroundStyle(ok.ink)
            .padding(.horizontal, zoom(7))
            .frame(height: zoom(height))
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(ok.raise2))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(ok.edge, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.22), radius: 1.5, y: 1)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { pillWidth = $0 }
            .position(x: pill, y: proxy.size.height / 2)
        }
    }

    private func arrow(pointsLeft: Bool) -> some View {
        let k = zoom.factor
        return Path { path in
            path.move(to: CGPoint(x: 3.6 * k, y: 0.9 * k))
            path.addLine(to: CGPoint(x: 0.9 * k, y: 4 * k))
            path.addLine(to: CGPoint(x: 3.6 * k, y: 7.1 * k))
        }
        .stroke(style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
        .frame(width: 4.5 * k, height: 8 * k)
        .scaleEffect(x: pointsLeft ? 1 : -1)
        .opacity(0.6)
    }

    private var label: String {
        guard time > 0 else { return L("agora") }
        return isSession ? moment.clock(moment.date(time)) : moment.onAxis(moment.date(time))
    }
}

extension View {
    /// Arrastar em qualquer lugar daqui adianta o relógio. Soltar perto de agora volta para agora.
    func scrubs(_ time: Binding<Double>, _ domain: ChartDomain, width: CGFloat, step: Double) -> some View {
        contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let hours = domain.hours(at: drag.location.x / max(1, width)), last = domain.to - (step < 1 ? 0.25 : 2)
                time.wrappedValue = hours < (domain.to - domain.from) * 0.012 ? 0 : min(last, (hours / step).rounded() * step)
            })
            .pointerStyle(.columnResize)
    }
}
