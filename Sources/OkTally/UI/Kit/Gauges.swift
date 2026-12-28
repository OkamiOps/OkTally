import SwiftUI

/// Riscado do que falta. Riscado, e não só vermelho: o aviso não pode depender da cor.
struct Hatch: View {
    var spacing: CGFloat = 6
    var strength: Double = 0.72
    var width: CGFloat = 1.25

    @Environment(\.ok) private var ok

    var body: some View {
        Canvas { context, size in Self.draw(&context, CGRect(origin: .zero, size: size), ok, spacing: spacing, strength: strength, width: width) }
            .accessibilityHidden(true)
    }

    static func draw(_ context: inout GraphicsContext, _ rect: CGRect, _ ok: OkInk, spacing: CGFloat = 6, strength: Double = 0.72, width: CGFloat = 1.25) {
        guard rect.width > 0, rect.height > 0 else { return }
        var inner = context
        inner.clip(to: Path(rect))
        inner.fill(Path(rect), with: .color(ok.alarmColor.opacity(0.10)))
        // Linhas que descem 35° para a direita.
        let slope = tan(35 * CGFloat.pi / 180), step = spacing / cos(35 * CGFloat.pi / 180)
        var lines = Path()
        var y = rect.minY - rect.width * slope
        while y < rect.maxY {
            lines.move(to: CGPoint(x: rect.minX, y: y))
            lines.addLine(to: CGPoint(x: rect.maxX, y: y + rect.width * slope))
            y += step
        }
        inner.stroke(lines, with: .color(ok.alarmColor.opacity(strength)), lineWidth: width)
    }
}

/// O que uma barra mostra, de 0 a 100. Forte é o que sobra, fraco é o que ainda vai ser usado,
/// riscado é o que falta.
struct GaugeReading: Equatable, Animatable {
    var left: Double
    var keep: Double
    var miss: Double

    init(_ point: QuotaCourse.Point) {
        left = point.left < 0.5 ? 0 : point.left
        keep = point.keep < 1 ? 0 : min(point.keep, left)
        miss = point.miss < 1 ? 0 : min(point.miss, 100 - left)
    }

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(left, .init(keep, miss)) }
        set { left = newValue.first; keep = newValue.second.first; miss = newValue.second.second }
    }
}

/// O medidor em pé: as colunas do menu. A altura e a largura chegam já no tamanho escolhido, porque
/// quem o usa põe coisas ao lado de cada nível.
struct GaugeColumn: View {
    let reading: GaugeReading
    let tone: ToneInk
    var width: CGFloat = 22
    var height: CGFloat = 148
    var radius: CGFloat = 5
    var hatch: CGFloat = 5

    @Environment(\.ok) private var ok

    var body: some View {
        let h = height / 100, left = reading.left * h, keep = reading.keep * h, miss = reading.miss * h
        ZStack(alignment: .bottom) {
            ok.well
            if miss > 0 { Hatch(spacing: hatch).frame(height: miss).offset(y: -left) }
            LinearGradient(colors: [tone.deep, tone.deepLow], startPoint: .top, endPoint: .bottom).frame(height: left)
            LinearGradient(colors: [tone.strong, tone.strongLow], startPoint: .top, endPoint: .bottom).frame(height: keep)
            if left > 0 { tone.cap.frame(height: 2).offset(y: -min(left, height - 2)) }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// O mesmo medidor, deitado.
struct GaugeBar: View {
    let reading: GaugeReading
    let tone: ToneInk
    var height: CGFloat = 6
    var track: Color?

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let height = zoom(self.height)
        GeometryReader { proxy in
            let w = proxy.size.width / 100, left = reading.left * w, keep = reading.keep * w, miss = reading.miss * w
            ZStack(alignment: .leading) {
                track ?? ok.track
                ok.alarmColor.opacity(0.58).frame(width: miss).offset(x: left)
                tone.deep.frame(width: left)
                tone.strong.frame(width: keep)
                if left > 0 { tone.cap.frame(width: max(2, height / 3)).offset(x: max(0, left - max(2, height / 3))) }
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: height / 2, style: .continuous))
        .accessibilityHidden(true)
    }
}
