import CoreGraphics
import Foundation

/// O atributo `d` de um `<path>` de SVG como um `CGPath`. Só o que os logos usam: o SVG inteiro
/// passaria pelo `NSImage`, que não deixa pintar com um degradê nem escala sem borrar.
enum SVGPath {
    static func parse(_ text: String) -> CGPath? {
        var reader = Reader(text)
        let path = CGMutablePath()
        var command: Character = " ", start = CGPoint.zero, last = CGPoint.zero
        // O segundo ponto de controle da curva anterior, que `S` e `T` espelham.
        var cubic: CGPoint?, quad: CGPoint?

        while let next = reader.command(repeating: command) {
            command = next
            let relative = next.isLowercase, origin = relative ? last : .zero
            func point() -> CGPoint? {
                guard let x = reader.number(), let y = reader.number() else { return nil }
                return CGPoint(x: origin.x + x, y: origin.y + y)
            }
            var newCubic: CGPoint?, newQuad: CGPoint?
            switch next.uppercased() {
            case "M":
                guard let p = point() else { return nil }
                path.move(to: p)
                start = p; last = p
                // Pares a mais depois de um M são linhas.
                command = relative ? "l" : "L"
            case "L":
                guard let p = point() else { return nil }
                path.addLine(to: p); last = p
            case "H":
                guard let x = reader.number() else { return nil }
                last = CGPoint(x: origin.x + x, y: last.y); path.addLine(to: last)
            case "V":
                guard let y = reader.number() else { return nil }
                last = CGPoint(x: last.x, y: origin.y + y); path.addLine(to: last)
            case "C":
                guard let a = point(), let b = point(), let p = point() else { return nil }
                path.addCurve(to: p, control1: a, control2: b); newCubic = b; last = p
            case "S":
                guard let b = point(), let p = point() else { return nil }
                path.addCurve(to: p, control1: mirror(cubic, around: last), control2: b); newCubic = b; last = p
            case "Q":
                guard let a = point(), let p = point() else { return nil }
                path.addQuadCurve(to: p, control: a); newQuad = a; last = p
            case "T":
                guard let p = point() else { return nil }
                let a = mirror(quad, around: last)
                path.addQuadCurve(to: p, control: a); newQuad = a; last = p
            case "A":
                guard let rx = reader.number(), let ry = reader.number(), let turn = reader.number(),
                      let large = reader.flag(), let sweep = reader.flag(), let p = point() else { return nil }
                addArc(to: path, from: last, to: p, rx: abs(rx), ry: abs(ry), turn: turn * .pi / 180, large: large, sweep: sweep)
                last = p
            case "Z":
                path.closeSubpath(); last = start
                // Depois de fechar é preciso um comando novo.
                command = " "
            default:
                return nil
            }
            cubic = newCubic; quad = newQuad
        }
        return reader.isAtEnd ? path : nil
    }

    private static func mirror(_ control: CGPoint?, around p: CGPoint) -> CGPoint {
        control.map { CGPoint(x: 2 * p.x - $0.x, y: 2 * p.y - $0.y) } ?? p
    }

    /// Um arco de elipse dado pelas pontas, como o SVG o escreve (apêndice F.6 da especificação).
    private static func addArc(to path: CGMutablePath, from a: CGPoint, to b: CGPoint, rx: CGFloat, ry: CGFloat, turn: CGFloat, large: Bool, sweep: Bool) {
        guard rx > 0, ry > 0, a != b else { return path.addLine(to: b) }
        let c = cos(turn), s = sin(turn), dx = (a.x - b.x) / 2, dy = (a.y - b.y) / 2
        let x = c * dx + s * dy, y = -s * dx + c * dy
        let grow = max(1, sqrt(x * x / (rx * rx) + y * y / (ry * ry)))
        let rx = rx * grow, ry = ry * grow
        let below = rx * rx * y * y + ry * ry * x * x
        let k = (large == sweep ? -1 : 1) * sqrt(max(0, (rx * rx * ry * ry - below) / below))
        let cx = k * rx * y / ry, cy = -k * ry * x / rx
        let from = atan2((y - cy) / ry, (x - cx) / rx)
        var sweepAngle = atan2((-y - cy) / ry, (-x - cx) / rx) - from
        if sweep, sweepAngle < 0 { sweepAngle += 2 * .pi }
        if !sweep, sweepAngle > 0 { sweepAngle -= 2 * .pi }
        let place = CGAffineTransform(translationX: c * cx - s * cy + (a.x + b.x) / 2, y: s * cx + c * cy + (a.y + b.y) / 2)
            .rotated(by: turn).scaledBy(x: rx, y: ry)
        let pieces = max(1, Int(ceil(abs(sweepAngle) / (.pi / 2) - 0.001))), step = sweepAngle / CGFloat(pieces), h = 4 / 3 * tan(step / 4)
        for i in 0..<pieces {
            let t = from + step * CGFloat(i), u = t + step
            path.addCurve(to: CGPoint(x: cos(u), y: sin(u)).applying(place),
                          control1: CGPoint(x: cos(t) - h * sin(t), y: sin(t) + h * cos(t)).applying(place),
                          control2: CGPoint(x: cos(u) + h * sin(u), y: sin(u) - h * cos(u)).applying(place))
        }
    }

    private struct Reader {
        private let text: [UInt8]
        private var at = 0

        init(_ text: String) { self.text = Array(text.utf8) }

        var isAtEnd: Bool { at >= text.count }

        private mutating func skipSpace() {
            while at < text.count, [0x20, 0x0A, 0x0D, 0x09, 0x2C].contains(text[at]) { at += 1 }
        }

        /// A próxima letra; sem letra, o comando anterior de novo, se ainda houver números.
        mutating func command(repeating last: Character) -> Character? {
            skipSpace()
            guard at < text.count else { return nil }
            let c = Character(UnicodeScalar(text[at]))
            if c.isLetter { at += 1; return c }
            return last == " " ? nil : last
        }

        /// As flags de um arco podem vir grudadas no número seguinte ("a1 1 0 012 2").
        mutating func flag() -> Bool? {
            skipSpace()
            guard at < text.count, text[at] == 0x30 || text[at] == 0x31 else { return nil }
            defer { at += 1 }
            return text[at] == 0x31
        }

        mutating func number() -> CGFloat? {
            skipSpace()
            let start = at
            if at < text.count, text[at] == 0x2D || text[at] == 0x2B { at += 1 }
            var dot = false
            while at < text.count {
                let c = text[at]
                if (0x30...0x39).contains(c) { at += 1 } else if c == 0x2E, !dot { dot = true; at += 1 } else { break }
            }
            if at < text.count, text[at] == 0x65 || text[at] == 0x45 {
                at += 1
                if at < text.count, text[at] == 0x2D || text[at] == 0x2B { at += 1 }
                while at < text.count, (0x30...0x39).contains(text[at]) { at += 1 }
            }
            return Double(String(decoding: text[start..<at], as: UTF8.self)).map { CGFloat($0) }
        }
    }
}
