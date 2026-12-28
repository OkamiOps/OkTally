import Foundation

/// Contas de cor em OKLab, o espaço em que o meio-termo entre duas cores é o que o olho também
/// vê no meio. Em RGB, laranja a caminho do grafite passa por um marrom sujo.
extension UsageRGB {
    private struct Lab {
        var l: Double, a: Double, b: Double
    }

    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    private static func gamma(_ v: Double) -> Double { v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055 }

    private var lab: Lab {
        let r = Self.linear(red), g = Self.linear(green), b = Self.linear(blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return Lab(l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                   a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                   b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    /// Luz de cada canal, que pode cair fora de 0…1 quando a cor não cabe em sRGB.
    private static func light(_ lab: Lab) -> [Double] {
        let l = pow(lab.l + 0.3963377774 * lab.a + 0.2158037573 * lab.b, 3)
        let m = pow(lab.l - 0.1055613458 * lab.a - 0.0638541728 * lab.b, 3)
        let s = pow(lab.l - 0.0894841775 * lab.a - 1.2914855480 * lab.b, 3)
        return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s]
    }

    private init(light: [Double]) {
        let c = light.map { Self.gamma(min(1, max(0, $0))) }
        self.init(red: c[0], green: c[1], blue: c[2])
    }

    /// `share` desta cor, o resto da outra.
    func mixed(_ share: Double, with other: UsageRGB) -> UsageRGB {
        let a = lab, b = other.lab, u = min(1, max(0, share))
        return UsageRGB(light: Self.light(Lab(l: b.l + (a.l - b.l) * u, a: b.a + (a.a - b.a) * u, b: b.b + (a.b - b.b) * u)))
    }

    /// Claridade 0…1, croma e matiz em graus. A croma baixa até a cor caber em sRGB.
    init(lightness: Double, chroma: Double, hue: Double) {
        let angle = hue * .pi / 180
        var c = chroma
        while true {
            let light = Self.light(Lab(l: lightness, a: c * cos(angle), b: c * sin(angle)))
            if c <= 0 || light.allSatisfy({ $0 >= -0.0005 && $0 <= 1.0005 }) {
                self.init(light: light)
                return
            }
            c -= 0.002
        }
    }

    var oklch: (lightness: Double, chroma: Double, hue: Double) {
        let p = lab, hue = atan2(p.b, p.a) * 180 / .pi
        return (p.l, hypot(p.a, p.b), hue < 0 ? hue + 360 : hue)
    }
}
