import SwiftUI

/// Os ícones de traço, num quadro de 20×20.
enum OkIcon: String {
    case refresh = "M16.2 8.2A6.6 6.6 0 1 0 16.6 11.6M16.6 4.4v4h-4"
    case window = "M5.8 3.8h8.4a3 3 0 0 1 3 3v6.4a3 3 0 0 1-3 3H5.8a3 3 0 0 1-3-3V6.8a3 3 0 0 1 3-3zM2.8 7.6h14.4"
    case gear = "M12.6 10a2.6 2.6 0 1 1-5.2 0 2.6 2.6 0 0 1 5.2 0zM10 2.6v2.2M10 15.2v2.2M2.6 10h2.2M15.2 10h2.2M4.8 4.8l1.5 1.5M13.7 13.7l1.5 1.5M4.8 15.2l1.5-1.5M13.7 6.3l1.5-1.5"
    case plus = "M10 4v12M4 10h12"
    case check = "M4.4 10.6l3.7 3.7 7.6-8.4"
    case close = "M5 5l10 10M15 5L5 15"
    case bell = "M5 13.8V9a5 5 0 0 1 10 0v4.8l1.4 1.6H3.6zM8.4 17.4h3.2"
    case bellOff = "M5 13.8V9a5 5 0 0 1 8.4-3.7M15 9v4.8l1.4 1.6H6.6M8.4 17.4h3.2M3.4 3.4l13.2 13.2"
    case island = "M5.4 3.8h9.2a2.8 2.8 0 0 1 2.8 2.8v6.4a2.8 2.8 0 0 1-2.8 2.8H5.4a2.8 2.8 0 0 1-2.8-2.8V6.6a2.8 2.8 0 0 1 2.8-2.8z"
    case left = "M12.2 4.8L7 10l5.2 5.2"
    case right = "M7.8 4.8L13 10l-5.2 5.2"
    case up = "M4.8 12.2L10 7l5.2 5.2"
    case down = "M4.8 7.8L10 13l5.2-5.2"
    case link = "M8.4 11.6a3.2 3.2 0 0 0 4.6 0l2.6-2.6a3.2 3.2 0 0 0-4.6-4.6l-1 1M11.6 8.4a3.2 3.2 0 0 0-4.6 0l-2.6 2.6a3.2 3.2 0 0 0 4.6 4.6l1-1"

    fileprivate static let notch = "M6.2 3.8v1.7a2 2 0 0 0 2 2h3.6a2 2 0 0 0 2-2V3.8z"
}

private struct SVGShape: Shape {
    let source: String
    var box: CGFloat = 20

    func path(in rect: CGRect) -> Path {
        guard let path = SVGPath.parse(source) else { return Path() }
        return Path(path).applying(CGAffineTransform(scaleX: rect.width / box, y: rect.height / box))
    }
}

struct IconView: View {
    let icon: OkIcon
    var size: CGFloat = 18
    /// No quadro de 20.
    var weight: CGFloat = 1.5

    @Environment(\.zoom) private var zoom

    var body: some View {
        let size = zoom(self.size)
        SVGShape(source: icon.rawValue)
            .stroke(style: StrokeStyle(lineWidth: weight * size / 20, lineCap: .round, lineJoin: .round))
            .overlay { if icon == .island { SVGShape(source: OkIcon.notch) } }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Os seis pontos: dá para arrastar.
struct Grip: View {
    var height: CGFloat = 14

    @Environment(\.zoom) private var zoom

    var body: some View {
        Canvas { context, size in
            let k = size.height / 14.5, r = 1.1 * k
            for x in [2.0, 7.0] {
                for y in [2.0, 7.25, 12.5] {
                    context.fill(Path(ellipseIn: CGRect(x: x * k - r, y: y * k - r, width: 2 * r, height: 2 * r)), with: .foreground)
                }
            }
        }
        .frame(width: zoom(height) * 0.62, height: zoom(height))
        .accessibilityHidden(true)
    }
}
