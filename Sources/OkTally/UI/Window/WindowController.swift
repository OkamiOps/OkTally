import AppKit
import Combine
import SwiftUI

/// Onde a janela está e o que está escolhido nela.
@MainActor
final class WindowRouter: ObservableObject {
    @Published var tab: WindowTab = .horizon
    /// Em que tipo de tela a janela está.
    @Published var screen = ScreenKind.monitor
    /// A conta aberta no painel do Horizonte e no de Contas.
    @Published var account: String?
    /// O painel de Contas mostra "Adicionar conta".
    @Published var isAdding = false
    /// Já com o provedor escolhido: "Outra conta" do Codex.
    @Published var addingKind: AccountKind?

    func add(_ kind: AccountKind? = nil) {
        addingKind = kind
        isAdding = true
        tab = .accounts
    }

    func open(_ account: String) {
        self.account = account
        isAdding = false
        tab = .accounts
    }
}

/// A única janela do app. Do AppKit, e não uma cena do SwiftUI: a ilha e o menu dela moram em
/// painéis fora de qualquer cena, e de lá `openWindow` não faz nada.
@MainActor
final class WindowController: NSObject, NSWindowDelegate {
    let router = WindowRouter()
    private let appModel: AppModel
    private let center: AccountsCenter
    private var window: NSWindow?
    private var sizeObserver: AnyCancellable?

    private static let size = CGSize(width: 1440, height: 986)
    private static let frameName = "okt.main"

    init(appModel: AppModel, center: AccountsCenter) {
        self.appModel = appModel
        self.center = center
    }

    var actions: AppActions {
        AppActions(openWindow: { [weak self] in self?.show($0) }, signIn: { [weak self] in self?.signIn($0) },
                   addAccount: { [weak self] in
                       self?.router.add()
                       self?.show(.accounts)
                   }, addKiro: { [weak self] in
                       self?.router.add(.kiro)
                       self?.show(.accounts)
                   })
    }

    func show(_ tab: WindowTab) {
        router.tab = tab
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Abre a conta e já começa o login dela.
    private func signIn(_ id: String) {
        let owner = AccountID.owner(of: id)
        router.open(owner)
        show(.accounts)
        center.signIn(owner)
    }

    private func makeWindow() -> NSWindow {
        let window = Self.frame(WindowView(appModel: appModel, router: router, center: center))
        window.delegate = self
        if !window.setFrameUsingName(Self.frameName) {
            // Do tamanho em que tudo aparece sem rolar, se a tela deixar.
            let screen = NSScreen.main ?? NSScreen.screens.first, zoom = appModel.display.zoom(on: ScreenKind(screen)), room = screen?.visibleFrame.size ?? Self.size
            window.setContentSize(CGSize(width: min(zoom(Self.size.width), room.width - 40), height: min(zoom(Self.size.height), room.height - 40)))
            window.center()
        }
        window.setFrameAutosaveName(Self.frameName)
        fit(window)
        // O valor é publicado um instante antes de mudar.
        sizeObserver = appModel.display.$textSizes.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in self?.window.map { self?.fit($0) } }
        return window
    }

    func windowDidChangeScreen(_ notification: Notification) { window.map(fit) }

    /// Usa o tamanho da tela em que a janela está.
    private func fit(_ window: NSWindow) {
        let screen = ScreenKind(window.screen ?? .main)
        if router.screen != screen { router.screen = screen }
        Self.fit(window, appModel.display.zoom(on: screen))
    }

    /// Não deixa a janela menor do que o tamanho escolhido pede. O `minSize` só vale para quem a puxa
    /// pela borda: a que já está pequena cresce aqui, com a barra de título parada.
    static func fit(_ window: NSWindow, _ zoom: Zoom) {
        window.minSize = smallest(zoom)
        var frame = window.frame
        let top = frame.maxY
        frame.size = CGSize(width: max(frame.width, window.minSize.width), height: max(frame.height, window.minSize.height))
        guard frame.size != window.frame.size else { return }
        frame.origin.y = top - frame.height
        window.setFrame(window.constrainFrameRect(frame, to: window.screen), display: true)
    }

    static func smallest(_ zoom: Zoom) -> CGSize { CGSize(width: zoom(980), height: zoom(620)) }

    /// A moldura da janela, com o que ela mostra.
    static func frame(_ content: some View) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "OkTally"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // Vazia de propósito: é ela que dá altura à barra e centraliza os três botões na linha das abas.
        window.toolbar = NSToolbar(identifier: "okt.window")
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.minSize = smallest(Zoom())
        let host = NSHostingView(rootView: content)
        // As abas moram na altura da barra. Se o SwiftUI souber dela, uma tela que rola se estende até
        // lá em cima e cobre as abas: os cliques param nela.
        host.safeAreaRegions = []
        window.contentView = host
        return window
    }

    func windowWillClose(_ notification: Notification) {
        center.cancelDraft()
        router.isAdding = false
        // Uma janela fechada que continua viva seguiria redesenhando a cada leitura.
        window?.contentView = nil
        window = nil
        sizeObserver = nil
    }
}

struct WindowView: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var router: WindowRouter
    @ObservedObject var center: AccountsCenter
    var fixedNow: Date?

    @Environment(\.ok) private var ok
    @State private var isRefreshing = false

    private var zoom: Zoom { appModel.display.zoom(on: router.screen) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let moment = Moment(now: fixedNow ?? timeline.date)
            VStack(spacing: 0) {
                bar(moment)
                screen(moment).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    ok.bg
                    LinearGradient(colors: [ok.lift, ok.bg], startPoint: .top, endPoint: .bottom).frame(height: zoom(150))
                }
            }
            .foregroundStyle(ok.ink)
        }
        .zoomed(appModel, on: router.screen)
        .inAppLanguage(appModel)
    }

    private func bar(_ moment: Moment) -> some View {
        ZStack {
            OkSegmented(label: L("Telas"), options: WindowTab.allCases.map { .init($0, $0.title) }, selection: router.tab,
                        height: 26, padding: 13, size: 13, radius: 9) { router.tab = $0 }
            HStack(spacing: zoom(4)) {
                Spacer()
                Text(appModel.lastReading.map(moment.ago) ?? "").font(OkFont.text(12.5)).foregroundStyle(ok.ink3)
                OkIconButton(icon: .refresh, label: L("Atualizar agora"), spinning: isRefreshing) {
                    guard !isRefreshing else { return }
                    isRefreshing = true
                    Task {
                        await appModel.refreshNow()
                        if router.tab == .usage { await appModel.loadAllAnalyticsIfStale(maxAge: 30) }
                        isRefreshing = false
                    }
                }
            }
            .padding(.trailing, zoom(16))
        }
        // A altura da barra de título, que não muda: as abas ficam na linha dos três botões.
        .frame(height: 54)
    }

    @ViewBuilder
    private func screen(_ moment: Moment) -> some View {
        switch router.tab {
        case .horizon: HorizonScreen(appModel: appModel, router: router, moment: moment)
        case .usage: UsageScreen(appModel: appModel, moment: moment)
        case .accounts: AccountsScreen(appModel: appModel, router: router, center: center, moment: moment)
        case .surfaces: SurfacesScreen(appModel: appModel, moment: moment)
        case .settings: SettingsScreen(appModel: appModel, router: router, moment: moment)
        }
    }
}

/// O título de uma tela: uma frase, e não o nome dela.
struct ScreenTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).okTitle(30).lineLimit(1).minimumScaleFactor(0.6)
            .contentTransition(.opacity)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Rola quando não cabe e, quando cabe, ocupa a altura toda: o que vem depois de um `Spacer` fica
/// embaixo.
struct FillingScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) { content.frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading) }
        }
    }
}

enum SidePanelWidth {
    static let usual: CGFloat = 330
    static let edge: CGFloat = 20
}

/// O painel à direita das telas.
struct SidePanel<Content: View>: View {
    var width: CGFloat = SidePanelWidth.usual
    @ViewBuilder let content: Content
    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        content
            .padding(.horizontal, zoom(SidePanelWidth.edge))
            .padding(.vertical, zoom(20))
            .frame(width: zoom(width))
            .frame(maxHeight: .infinity, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(ok.raise))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ok.grid, lineWidth: 1))
    }
}
