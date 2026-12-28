import SwiftUI

/// Um botão com texto. `solid` é a ação principal; só uma por lugar.
struct OkButton: View {
    let title: String
    var icon: OkIcon?
    var solid = false
    var height: CGFloat = 30
    var padding: CGFloat = 12
    var size: CGFloat = 13
    let action: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: zoom(7)) {
                if let icon { IconView(icon: icon, size: 15, weight: 1.6) }
                Text(title).font(OkFont.text(size, 560)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(solid ? ok.on : ok.ink)
            .padding(.horizontal, zoom(padding))
            .frame(height: zoom(height))
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(solid ? ok.solid : hovering ? ok.raise2 : ok.track)
                .opacity(solid && hovering ? 0.88 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .onHover { hovering = $0 }
    }
}

struct OkIconButton: View {
    let icon: OkIcon
    let label: String
    var size: CGFloat = 30
    var iconSize: CGFloat = 16
    var spinning = false
    let action: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            IconView(icon: icon, size: iconSize)
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(spinning ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default, value: spinning)
                .foregroundStyle(hovering ? ok.ink : ok.ink2)
                .frame(width: zoom(size), height: zoom(size))
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering ? ok.raise2 : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .onHover { hovering = $0 }
    }
}

/// Duas ou mais opções numa trilha, com a escolhida em relevo.
struct OkSegmented<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let title: String
        /// Um ponto vermelho ao lado do texto.
        var alarm = false
        /// Os seis pontos antes do texto: esta se faz arrastando.
        var grip = false
        /// O tamanho desta letra, quando é ele que se escolhe.
        var size: CGFloat?
        /// O que o VoiceOver diz, quando o texto sozinho não basta.
        var spoken: String?
        var id: Value { value }

        init(_ value: Value, _ title: String, alarm: Bool = false, grip: Bool = false, size: CGFloat? = nil, spoken: String? = nil) {
            self.value = value
            self.title = title
            self.alarm = alarm
            self.grip = grip
            self.size = size
            self.spoken = spoken
        }
    }

    let label: String
    let options: [Option]
    let selection: Value?
    var height: CGFloat = 22
    var padding: CGFloat = 10
    var size: CGFloat = 12
    var radius: CGFloat = 8
    let pick: (Value) -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var hovered: Value?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                let on = option.value == selection
                Button { pick(option.value) } label: {
                    HStack(spacing: zoom(6)) {
                        if option.grip { Grip(height: 10) }
                        Text(option.title).font(OkFont.text(option.size ?? size, 550)).lineLimit(1).fixedSize()
                            // Letras de tamanhos diferentes ficam na mesma linha de base.
                            .offset(y: option.size.map { ($0 - size) * -0.36 * zoom.factor } ?? 0)
                        if option.alarm { Circle().fill(ok.alarmColor).frame(width: zoom(6), height: zoom(6)) }
                    }
                    .foregroundStyle(on || hovered == option.value ? ok.ink : ok.ink2)
                    .padding(.horizontal, zoom(padding))
                    .frame(height: zoom(height))
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: radius - 2, style: .continuous).fill(ok.pick)
                                .overlay(RoundedRectangle(cornerRadius: radius - 2, style: .continuous).strokeBorder(ok.edge, lineWidth: 0.5))
                                .shadow(color: .black.opacity(0.18), radius: 1, y: 1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in if inside { hovered = option.value } else if hovered == option.value { hovered = nil } }
                .accessibilityLabel(option.spoken ?? option.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(zoom(2))
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(ok.track))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct OkSwitch: View {
    let label: String
    let isOn: Bool
    let toggle: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let height = zoom(22), edge = zoom(2), knob = height - 2 * edge
        Button(action: toggle) {
            Capsule().fill(isOn ? ok.solid : ok.off)
                .frame(width: zoom(36), height: height)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(isOn ? ok.on : (ok.isDark ? ok.ink : .white))
                        .frame(width: knob, height: knob)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                        .padding(edge)
                }
                .animation(.snappy(duration: 0.18), value: isOn)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? L("Ligado") : L("Desligado"))
        .accessibilityAddTraits(.isToggle)
    }
}

/// "Aparece aqui": a mesma marca em todo o app.
struct CheckMark: View {
    let isOn: Bool
    var size: CGFloat = 18

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        ZStack {
            if isOn {
                Circle().fill(ok.solid)
                IconView(icon: .check, size: size * 0.72, weight: 2.4).foregroundStyle(ok.on)
            } else {
                Circle().strokeBorder(ok.ink3, lineWidth: 1.1)
            }
        }
        .frame(width: zoom(size), height: zoom(size))
    }
}

/// Um campo de texto da cara do app.
struct OkField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure = false
    var focusesOnAppear = false
    var onCommit: () -> Void = {}

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if isSecure { SecureField("", text: $text) } else { TextField("", text: $text) }
        }
        .textFieldStyle(.plain)
        .font(OkFont.text(14))
        .foregroundStyle(ok.ink)
        .focused($focused)
        .onSubmit(onCommit)
        .onChange(of: focused) { was, isNow in if was, !isNow { onCommit() } }
        .onAppear { if focusesOnAppear { focused = true } }
        // O do sistema sai quase da cor do texto, e um exemplo não pode parecer preenchido.
        .background(alignment: .leading) { if text.isEmpty { Text(placeholder).font(OkFont.text(14)).foregroundStyle(ok.ink3).lineLimit(1).accessibilityHidden(true) } }
        .padding(.horizontal, zoom(11))
        .frame(height: zoom(34))
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ok.track))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(focused ? ok.ink2 : ok.line, lineWidth: 1))
        .accessibilityLabel(placeholder)
    }
}

/// Uma linha fina do tema.
struct Rule: View {
    @Environment(\.ok) private var ok
    var body: some View { Rectangle().fill(ok.line).frame(height: 1) }
}
