// Sources/OkTally/UI/Notch/NotchIslandPanel.swift
import SwiftUI
import AppKit

/// A janela da ilha flutuante: a pílula no topo da tela primária quando não existe
/// recorte físico em tela nenhuma.
///
/// ## Por que uma janela NOSSA, e não o estilo `floating` do `DynamicNotchKit`
///
/// O pacote tem um `DynamicNotchStyle.floating` e a primeira leitura sugere que ele
/// resolveria tudo. Ele não resolve — e o motivo está escrito na documentação dele, em uma
/// linha fácil de passar batido: *"When using the `floating` style, this framework does
/// not support compact mode. Calling `compact(on:)` on these devices will automatically
/// hide the window."* No código é literal: `_compact` começa com
/// `if effectiveStyle(for: screen).isFloating { await hide(); return }`, e a
/// `NotchlessView` desenha SÓ o conteúdo expandido — em qualquer estado que não seja
/// `.expanded` ela se desloca para fora da tela.
///
/// Ou seja: em `floating` o pacote entrega um painel que ou está aberto ou não existe. O
/// pedido é o contrário — uma pílula discreta o dia inteiro, que só cresce no hover. Além
/// disso a `NotchlessView` monta o fundo com `VisualEffectView(material: .popover)`, que é
/// vidro; o painel deste app é preto sólido por decisão explícita do dono.
///
/// O que APROVEITAMOS do pacote, então, é o desenho da janela em si — e é pouco: um
/// `NSPanel` `.borderless` + `.nonactivatingPanel`, `level` alto e
/// `canJoinAllSpaces`+`stationary`. São ~15 linhas replicadas aqui de propósito, e em
/// troca esta janela não tem o observador interno que recria tudo em `NSScreen.screens[0]`
/// (ver `NotchHUDController.reanchor()`), não tem estado escondido e não some quando pedimos
/// para ela ficar compacta.
///
/// O conteúdo, esse sim, é compartilhado com o modo notch: os mesmos itens quando fechada, a mesma
/// `IslandOpen` quando aberta.
@MainActor
final class NotchIslandPanel {
    /// Estado da ilha em forma observável.
    ///
    /// Trocar o `rootView` do `NSHostingView` também mudaria a tela, mas mataria a
    /// animação: `withAnimation` precisa de uma mudança que o SwiftUI reconheça como sua,
    /// e uma raiz substituída por fora não é. Com um `@Published` a transição
    /// fechado↔expandido é a mesma mola do modo notch.
    @MainActor
    final class State: ObservableObject {
        @Published var isExpanded = false
    }

    private let appModel: AppModel
    private let preferences: PreferencesStore
    /// Abrir o menu, na conta clicada (ou na que estava). O controller é quem sabe onde ancorá-lo.
    private let onOpen: (NSScreen, String?) -> Void
    private let onAdjust: () -> Void
    /// Ela abriu: o menu, que nasce embaixo dela, sai da frente.
    private let onExpand: () -> Void
    /// Mudou de lugar.
    private let onMove: () -> Void

    private let state = State()
    private var panel: NSPanel?
    private var host: NSHostingView<NotchIslandContainer>?
    private var screen: NSScreen?
    private var collapseTask: Task<Void, Never>?
    private var resizeTask: Task<Void, Never>?
    /// Uma linha está sendo arrastada: sair com o mouse não fecha.
    private var isHoldingRow = false

    /// Onde o dono largou a pílula NESTA tela, como fração de 0 a 1 da largura. Começa no
    /// centro e é recarregada a cada troca de tela.
    private var fraction: CGFloat = NotchIslandGeometry.centerFraction
    /// Distância entre o cursor e o centro da pílula no instante em que o arrasto começou.
    /// `nil` = não há arrasto em curso.
    private var dragAnchorOffset: CGFloat?

    /// Quem garante que nenhum `setFrame` aconteça de dentro de um passe de layout do
    /// AppKit — a causa do crash de 2026-08-15. Ver `NotchLayoutGate`.
    private var gate = NotchLayoutGate()

    /// Respiro dos LADOS e de BAIXO da pílula, dentro da janela, para a sombra caber.
    ///
    /// `fittingSize` mede o LAYOUT e a sombra não faz parte dele: sem esta margem a
    /// janela nasceria do tamanho exato da pílula e cortaria a sombra rente à borda,
    /// deixando um halo quadrado. Não é altura de conteúdo — é moldura da janela.
    ///
    /// Em CIMA não há margem nenhuma, e isso é o conserto da reclamação principal: a
    /// pílula encosta na borda de cima da tela, dentro da região vazia da barra de menu,
    /// como um recorte que a tela não tem. Qualquer respiro ali reabriria o vão que fazia
    /// o painel parecer uma janelinha solta sobre a barra de ferramentas do navegador.
    /// Sombra para cima também não existiria: não há nada acima da borda da tela.
    private static let shadowMargin: CGFloat = 16

    /// Mesmos tempos do modo notch (`NotchHUDController.hoverChanged`), pelo mesmo motivo:
    /// o cursor cruza o topo da tela o dia inteiro indo para outro lugar, e fechar no
    /// primeiro pixel de saída faria a pílula piscar em cada travessia.
    private static let collapseDelay: Duration = .milliseconds(220)

    /// Duração da mola de fechar. A janela só encolhe DEPOIS disso — encolher junto
    /// cortaria a lista enquanto ela ainda está desaparecendo.
    private static let shrinkDelay: Duration = .milliseconds(360)

    init(appModel: AppModel, preferences: PreferencesStore, onOpen: @escaping (NSScreen, String?) -> Void, onAdjust: @escaping () -> Void,
         onExpand: @escaping () -> Void, onMove: @escaping () -> Void) {
        self.appModel = appModel
        self.preferences = preferences
        self.onOpen = onOpen
        self.onAdjust = onAdjust
        self.onExpand = onExpand
        self.onMove = onMove
    }

    var isVisible: Bool { panel != nil }
    var isExpanded: Bool { state.isExpanded }

    /// Onde o popover deve se pendurar: a borda de baixo da pílula, em coordenadas de
    /// tela. `nil` quando a ilha não está na tela.
    var anchorBottomY: CGFloat? {
        guard let panel else { return nil }
        return panel.frame.minY + Self.shadowMargin
    }

    /// Onde ela está na largura da tela, de 0 a 1.
    var place: Double { Double(fraction) }

    func move(to place: Double) {
        fraction = NotchIslandGeometry.clampFraction(CGFloat(place))
        persistFraction()
        scheduleLayout()
    }

    /// O mesmo, com ela fechada: ao abrir o menu a partir da lista, a janela ainda está alta.
    var closedBottomY: CGFloat? { screen.map { $0.frame.maxY - appModel.display.zoom(on: ScreenKind($0))(36) } }

    /// Em que X o popover deve se centralizar. Deixou de ser o meio da tela no dia em que
    /// a pílula passou a poder ser arrastada: um popover no centro pendurado numa pílula
    /// encostada na borda seria um balão apontando para o nada.
    var anchorCenterX: CGFloat? { panel?.frame.midX }

    /// Mostra (ou remaneja) a ilha nesta tela. Idempotente: chamar de novo com a mesma
    /// tela só reposiciona.
    func show(on screen: NSScreen) {
        if self.screen !== screen {
            // Cada tela guarda a própria posição: o dono arrasta a pílula para um canto no
            // monitor da esquerda e para outro no da direita.
            fraction = NotchIslandGeometry.clampFraction(
                CGFloat(preferences.islandFraction(screenId: Self.screenId(screen))
                        ?? Double(NotchIslandGeometry.centerFraction))
            )
        }
        self.screen = screen
        let isNewPanel = panel == nil
        if isNewPanel { build() }
        if isNewPanel {
            // Janela recém-criada: ela ainda não está na tela, logo não existe passe de
            // constraints em curso para ela e posicionar AGORA é seguro. É também o
            // único jeito de ela não aparecer um giro inteiro no canto de baixo da tela,
            // que é onde uma `NSPanel` de `contentRect: .zero` nasce.
            applyLayout(animated: false)
        } else {
            scheduleLayout()
        }
        panel?.orderFrontRegardless()
    }

    /// O identificador do display, para a posição não se confundir entre monitores. O
    /// número do `NSScreen` é estável enquanto a tela estiver plugada, que é exatamente o
    /// tempo em que a posição importa; sem ele (caso que a documentação não promete que
    /// não acontece) todas as telas caem numa chave só, o que é pior mas não quebra.
    static func screenId(_ screen: NSScreen) -> String {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return number.map { "display\($0.uint32Value)" } ?? "display-unknown"
    }

    func close() {
        collapseTask?.cancel()
        collapseTask = nil
        resizeTask?.cancel()
        resizeTask = nil
        panel?.orderOut(nil)
        panel = nil
        host = nil
        screen = nil
        dragAnchorOffset = nil
        gate.reset()
        state.isExpanded = false
    }

    // MARK: - Janela

    private func build() {
        let host = NSHostingView(rootView: NotchIslandContainer(
            appModel: appModel,
            state: state,
            screen: ScreenKind(screen),
            margin: Self.shadowMargin,
            onTap: { [weak self] in self?.tapped() },
            onOpen: { [weak self] in self?.openRequested($0) },
            onAdjust: { [weak self] in
                self?.collapse()
                self?.onAdjust()
            },
            onHold: { [weak self] in self?.isHoldingRow = $0 },
            onResize: { [weak self] in self?.contentResized() },
            onHover: { [weak self] in self?.hoverChanged($0) },
            onDragChanged: { [weak self] in self?.dragChanged() },
            onDragEnded: { [weak self] in self?.dragEnded() },
            onRecenter: { [weak self] in self?.recenter() }
        ))
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // ## A linha que fecha o crash
        //
        // O `NSHostingView` NÃO é o `contentView`: ele mora dentro de uma `NSView` burra
        // que é. Parece um detalhe de encanamento e é a correção inteira.
        //
        // Enquanto ele é o `contentView`, o `updateConstraints` dele roda
        // `updateWindowContentSizeExtremaIfNecessary` — que existe para empurrar
        // tamanho mínimo/máximo de conteúdo para a JANELA e, para descobrir esses
        // números, roda uma passada INTEIRA do view graph. Nessa passada o SwiftUI
        // chama `updateTransform`, descobre que a transformada da view envelheceu
        // (envelheceu porque a janela mudou de tamanho e de lugar — a ilha faz isso a
        // cada hover) e pede outra atualização: `graphDidChange` → `requestUpdate` →
        // `setNeedsUpdateConstraints:`. Ou seja, a janela é remarcada como precisando de
        // passe de constraints DE DENTRO do próprio passe. O AppKit conta essas voltas e
        // desiste levantando `NSException` em `_postWindowNeedsUpdateConstraints`, que
        // num app de barra de menu chega em `+[NSApplication _crashOnException:]` e mata
        // o processo. É o crash de 2026-08-15, quadros 3 a 17 do backtrace.
        //
        // Repare que o laço é todo entre AppKit e SwiftUI: ele não precisa que o NOSSO
        // `setFrame` esteja rodando naquele instante, só que a janela tenha se mexido.
        // Por isso adiar o `setFrame` (ver `scheduleLayout`) reduz o problema mas não o
        // elimina — medido em app construído, com a ilha ainda morrendo no hover.
        //
        // Aninhado, `updateWindowContentSizeExtremaIfNecessary` sai cedo (não há janela
        // para dimensionar a partir dele: `contentMinSize` fica em zero — medido), o
        // `updateConstraints` deixa de rodar o view graph, e o laço não tem por onde
        // começar. O que perdemos é o dimensionamento automático da janela pelo conteúdo,
        // que nunca usamos: quem dimensiona esta janela é `applyLayout`, à mão, por
        // `NotchIslandGeometry`.
        //
        // `.intrinsicContentSize` fica porque é dele que sai o `fittingSize` que
        // `applyLayout` mede; sem ele o `fittingSize` desaba para (0, 0) — medido — e a
        // ilha nunca apareceria.
        host.sizingOptions = [.intrinsicContentSize]
        let contentView = NSView()
        contentView.addSubview(host)
        panel.contentView = contentView
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // A sombra é desenhada pelo SwiftUI, seguindo a curva da pílula. A do AppKit
        // seguiria o retângulo da janela — que é transparente — e viraria um borrão
        // quadrado em volta do nada.
        panel.hasShadow = false
        // Mesmo degrau do painel do notch: o popover, que nasce logo abaixo, fica um
        // acima (ver `NotchPopoverPanel`).
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        self.panel = panel
        self.host = host
    }

    /// Pede um layout para o PRÓXIMO giro do runloop.
    ///
    /// Este é o único caminho que hover, arrasto e ímã podem usar, e o "próximo giro" é a
    /// correção inteira do crash: um callback do SwiftUI pode estar rodando DENTRO do
    /// passe de constraints da janela (o hover é reavaliado quando a geometria muda
    /// embaixo de um cursor parado — e ela muda porque somos nós que a mudamos), e mexer
    /// no frame lá de dentro faz o AppKit levantar exceção. Fora do passe, o mesmo
    /// `setFrame` é banal. Ver `NotchLayoutGate`.
    private func scheduleLayout(animated: Bool = false) {
        guard gate.request(animated: animated) else { return }
        enqueueLayoutTurn()
    }

    /// O giro em si. Uma `Task` no `MainActor` é drenada pela fila principal ENTRE as
    /// chamadas do runloop — nunca de dentro do commit do `CATransaction` onde o passe de
    /// constraints mora.
    private func enqueueLayoutTurn() {
        Task { [weak self] in
            self?.runScheduledLayout()
        }
    }

    private func runScheduledLayout() {
        guard let animated = gate.begin() else { return }
        applyLayout(animated: animated)
        if gate.end() { enqueueLayoutTurn() }
    }

    /// Reconcilia tamanho e posição da janela com o que o conteúdo pede AGORA.
    ///
    /// `fittingSize` é a medida do SwiftUI já resolvida — nenhuma altura é cravada aqui,
    /// nem podia ser: a lista expandida tem de uma a cinco linhas. A conta de ONDE isso
    /// vai parar não mora aqui: é `NotchIslandGeometry`, que é pura e testada, porque
    /// posição de janela é a única parte deste painel que PNG nenhum revela.
    ///
    /// NUNCA chame isto direto de um callback do SwiftUI — é o que causava o crash. O
    /// caminho é `scheduleLayout`. A única exceção é a janela recém-criada, que ainda não
    /// está na tela e portanto não tem passe de constraints em curso.
    ///
    /// - Parameter animated: só o ímã do centro anima. Todo o resto (expandir, encolher,
    ///   reancorar) tem de ser instantâneo: animar a JANELA junto com a mola do conteúdo
    ///   daria duas velocidades para a mesma transição.
    private func applyLayout(animated: Bool) {
        guard let panel, let host, let screen else { return }
        host.layoutSubtreeIfNeeded()
        let measured = host.fittingSize
        guard measured.width > 0, measured.height > 0 else { return }
        // `fittingSize` mede a janela inteira (pílula + margens da sombra); a geometria
        // raciocina sobre a PÍLULA, que é o que o dono vê e o que precisa caber na tela.
        let pill = CGSize(
            width: measured.width - Self.shadowMargin * 2,
            height: measured.height - Self.shadowMargin
        )
        let frame = NotchIslandGeometry.windowFrame(
            screenFrame: screen.frame,
            pillSize: pill,
            horizontalMargin: Self.shadowMargin,
            bottomMargin: Self.shadowMargin,
            fraction: fraction
        )
        // Nada mudou → não mexe. Não é micro-otimização: um `setFrame` redundante
        // envelhece a transformada do `NSHostingView`, que pede outro passe de
        // constraints, que mede de novo, que chega aqui de novo. É esse laço que o AppKit
        // conta e no qual ele desiste levantando exceção — a guarda o corta na origem.
        // A tolerância existe porque o AppKit devolve o frame já alinhado ao backing
        // store: comparar por igualdade exata faria a guarda nunca valer.
        guard !Self.isSameFrame(frame, panel.frame) else {
            syncHostFrame(size: frame.size)
            return
        }
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
        syncHostFrame(size: frame.size)
    }

    /// O `contentView` acompanha o tamanho da janela — e só quando ele mudou, pelo mesmo
    /// motivo da guarda acima.
    private func syncHostFrame(size: CGSize) {
        guard let host else { return }
        let target = NSRect(origin: .zero, size: size)
        guard !Self.isSameFrame(target, host.frame) else { return }
        host.frame = target
    }

    /// Igualdade com folga sub-ponto: absorve o ruído de ponto flutuante e o alinhamento
    /// do backing store sem engolir movimento de verdade (um arrasto move pontos, não
    /// décimos).
    private static func isSameFrame(_ a: CGRect, _ b: CGRect) -> Bool {
        let epsilon: CGFloat = 0.1
        return abs(a.origin.x - b.origin.x) < epsilon
            && abs(a.origin.y - b.origin.y) < epsilon
            && abs(a.size.width - b.size.width) < epsilon
            && abs(a.size.height - b.size.height) < epsilon
    }

    // MARK: - Hover e clique

    /// A janela CRESCE antes da animação e só ENCOLHE depois dela. Cortar isso pelo meio
    /// apararia a lista contra a borda da janela justamente enquanto ela entra ou sai.
    private func hoverChanged(_ hovering: Bool) {
        // Durante o arrasto a janela anda embaixo do cursor e o AppKit dispara
        // entrou/saiu a cada passo. Obedecer a isso faria a pílula abrir e fechar
        // enquanto ela é arrastada — o gesto ficaria impossível de mirar.
        guard dragAnchorOffset == nil else { return }
        collapseTask?.cancel()
        if hovering {
            if !appModel.display.islandOpensOnClick { expand() }
        } else if state.isExpanded {
            collapseTask = Task { [weak self] in
                try? await Task.sleep(for: Self.collapseDelay)
                guard !Task.isCancelled, let self else { return }
                guard !isHoldingRow else { return hoverChanged(false) }
                collapse()
            }
        }
    }

    private func expand() {
        guard !state.isExpanded else { return }
        onExpand()
        resizeTask?.cancel()
        withAnimation(.timingCurve(0.2, 0.85, 0.25, 1, duration: 0.3)) { state.isExpanded = true }
        scheduleLayout()
        // Segunda medição um giro depois. `layoutSubtreeIfNeeded` costuma bastar para
        // esvaziar a atualização pendente do SwiftUI, mas não é contratual: se ela
        // ficar para o próximo ciclo, a primeira medida ainda é a da pílula fechada e
        // a lista nasceria aparada. Medir de novo é barato; nascer cortado, não.
        resizeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            self?.scheduleLayout()
        }
    }

    private func collapse() {
        guard state.isExpanded else { return }
        withAnimation(.timingCurve(0.4, 0, 0.6, 1, duration: 0.22)) { state.isExpanded = false }
        resizeTask?.cancel()
        resizeTask = Task { [weak self] in
            try? await Task.sleep(for: Self.shrinkDelay)
            guard !Task.isCancelled else { return }
            self?.scheduleLayout()
        }
    }

    /// O que está escrito na pílula mudou de largura (um horário apareceu, uma conta entrou).
    private func contentResized() {
        guard resizeTask == nil || resizeTask?.isCancelled == true || !state.isExpanded else { return }
        scheduleLayout()
    }

    private func tapped() {
        if appModel.display.islandOpensOnClick, !state.isExpanded { expand() } else { openRequested(nil) }
    }

    // MARK: - Arrasto horizontal

    /// O dono está arrastando a pílula pelo topo da tela.
    ///
    /// ## Por que a posição vem do `NSEvent`, e não da translação do gesto
    ///
    /// O gesto do SwiftUI mede a partir da view — e a view mora dentro da janela que este
    /// método MOVE. Assim que a janela acompanha o cursor, a translação volta para perto
    /// de zero e a pílula trava: a conta se morde. `NSEvent.mouseLocation` está em
    /// coordenadas de TELA, que é o único referencial que não anda junto.
    ///
    /// O gesto continua servindo para uma coisa que o `NSEvent` não dá: o limiar de 4pt
    /// que separa um clique de um arrasto.
    private func dragChanged() {
        guard let panel, let screen else { return }
        let mouseX = NSEvent.mouseLocation.x
        if dragAnchorOffset == nil {
            // A pílula não pula para debaixo do cursor: ela mantém a distância que tinha
            // quando o arrasto começou, que é o que faz o gesto parecer que se está
            // segurando a coisa, e não empurrando.
            dragAnchorOffset = panel.frame.midX - mouseX
            collapseTask?.cancel()
            resizeTask?.cancel()
        }
        fraction = NotchIslandGeometry.fraction(
            forCenterX: mouseX + (dragAnchorOffset ?? 0),
            screenFrame: screen.frame
        )
        scheduleLayout()
    }

    /// Soltou. O ímã do centro decide se a posição escolhida vale como está, e só então
    /// ela é gravada — arrastar sem soltar não pode deixar rastro nas preferências.
    private func dragEnded() {
        defer { dragAnchorOffset = nil }
        guard let screen else { return }
        fraction = NotchIslandGeometry.snappedFraction(fraction, screenFrame: screen.frame)
        persistFraction()
        scheduleLayout(animated: true)
    }

    /// Duplo clique: de volta ao meio da tela.
    private func recenter() {
        fraction = NotchIslandGeometry.centerFraction
        persistFraction()
        scheduleLayout(animated: true)
    }

    private func persistFraction() {
        guard let screen else { return }
        preferences.setIslandFraction(Double(fraction), screenId: Self.screenId(screen))
        onMove()
    }

    private func openRequested(_ account: String?) {
        guard let screen else { return }
        collapseTask?.cancel()
        collapse()
        onOpen(screen, account)
    }
}

/// O que o `NSHostingView` hospeda: a ilha mais a margem da sombra.
struct NotchIslandContainer: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var state: NotchIslandPanel.State
    let screen: ScreenKind
    let margin: CGFloat
    let onTap: () -> Void
    let onOpen: (String?) -> Void
    let onAdjust: () -> Void
    let onHold: (Bool) -> Void
    let onResize: () -> Void
    let onHover: (Bool) -> Void
    let onDragChanged: () -> Void
    let onDragEnded: () -> Void
    let onRecenter: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let moment = Moment(now: timeline.date)
            ZStack(alignment: .top) {
                if state.isExpanded {
                    IslandOpen(appModel: appModel, moment: moment, open: { onOpen($0) }, adjust: onAdjust, holding: onHold)
                        .transition(.modifier(active: IslandReveal(progress: 0), identity: IslandReveal(progress: 1)))
                } else {
                    IslandPill(appModel: appModel, news: appModel.islandNews, moment: moment)
                        .overlay(IslandShape(radius: appModel.display.zoom(on: screen)(14)).stroke(.white.opacity(0.08), lineWidth: 1))
                        .contentShape(Rectangle())
                        // Declarado ANTES do clique simples de propósito: com os dois registrados, o
                        // SwiftUI segura o simples até o intervalo do duplo passar, e o menu não abre
                        // no primeiro clique de um duplo clique de recentrar.
                        .onTapGesture(count: 2, perform: onRecenter)
                        .onTapGesture(perform: onTap)
                        // O limiar separa clique de arrasto: sem ele, o tremor da mão entre apertar e
                        // soltar viraria um micro-arrasto e mataria o clique.
                        .gesture(DragGesture(minimumDistance: NotchIslandGeometry.dragThreshold)
                            .onChanged { _ in onDragChanged() }
                            .onEnded { _ in onDragEnded() })
                        .transition(.opacity.animation(.easeOut(duration: 0.12)))
                        .animation(.easeOut(duration: 0.25), value: appModel.islandNews)
                }
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.45), radius: 10, y: 3)
            .onHover(perform: onHover)
        }
        .zoomed(appModel, on: screen)
        .inAppLanguage(appModel)
        // Margem só dos lados e embaixo. Em cima a pílula encosta na borda da janela,
        // que por sua vez encosta na borda da tela — ver `shadowMargin`.
        .padding(.horizontal, margin)
        .padding(.bottom, margin)
        .fixedSize()
        .onGeometryChange(for: CGSize.self, of: \.size) { _ in onResize() }
        // ESTA linha é o conserto do "expande, se move e depois volta".
        //
        // A janela muda de tamanho de uma vez (é um `setFrame`), o conteúdo cresce animado. Enquanto
        // isso a janela já está alta e a pílula ainda é pequena — e o `NSHostingView` centraliza o
        // que sobra. O resultado é a pílula descendo até o meio de uma janela invisível e voltando.
        // Grudando o conteúdo no TOPO da janela (cuja borda de cima é fixa por construção), a única
        // coisa que se mexe é a borda de baixo, que é o que crescer significa.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Abre a partir da pílula: de uma faixa no meio até a lista inteira.
private struct IslandReveal: ViewModifier, Animatable {
    var progress: CGFloat

    @Environment(\.zoom) private var zoom

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.mask(alignment: .top) {
            GeometryReader { proxy in
                IslandShape(radius: (14 + 8 * progress) * zoom.factor)
                    .frame(width: proxy.size.width * (0.66 + 0.34 * progress), height: max(zoom(36), proxy.size.height * (0.1 + 0.9 * progress)))
                    .frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }
}
