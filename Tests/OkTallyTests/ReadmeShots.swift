import SwiftUI
import XCTest
@testable import OkTally

/// As imagens do README, com as contas de demonstração: `bash Scripts/readme_images.sh`.
@MainActor
final class ReadmeShots: XCTestCase {
    func testScenes() async throws {
        guard let path = ProcessInfo.processInfo.environment["OKT_README"] else { throw XCTSkip("só com OKT_README") }
        let folder = URL(filePath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        OkFont.useThinStrokes()
        defer { UserDefaults.standard.removeObject(forKey: "AppleFontSmoothing") }
        let model = try await DemoData.model(tokens: true), moment = Moment(now: DemoData.now)
        model.menuSelection = "codex"
        model.display.island = SurfaceSetup(picks: ["claude", "codex"], look: .bars)
        model.display.bar = SurfaceSetup(picks: ["devin"], look: .numbers, ending: .whenShort)
        model.display.islandPlace = 0.5
        let center = AccountsCenter(appModel: model, services: .forTest(readyHere: [.antigravity, .devin]))
        func window(_ tab: WindowTab, _ size: CGSize, _ account: String? = nil) -> some View {
            let router = WindowRouter()
            router.tab = tab
            router.account = account
            return WindowChrome { WindowView(appModel: model, router: router, center: center, fixedNow: DemoData.now) }.frame(width: size.width, height: size.height)
        }
        func save(_ name: String, _ view: some View, _ size: CGSize) throws { try Snapshot.png(view, size: size).write(to: folder.appending(path: name + ".png")) }

        try save("desktop", Desktop(model: model, moment: moment) { window(.horizon, CGSize(width: 1150, height: 948), "devin") }, CGSize(width: 1728, height: 1080))
        try save("usage", window(.usage, CGSize(width: 1240, height: 1084)), CGSize(width: 1240, height: 1084))
        try save("surfaces", window(.surfaces, CGSize(width: 1240, height: 860)), CGSize(width: 1240, height: 860))
        try save("island", IslandOpen(appModel: model, moment: moment, open: { _ in }, adjust: {}, initialHover: "claude")
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Wallpaper(window: CGRect(x: 160, y: 330, width: 700, height: 330)))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)), CGSize(width: 960, height: 458))
    }
}

/// A moldura que o Mac põe em volta da janela.
private struct WindowChrome<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .overlay(alignment: .topLeading) {
                HStack(spacing: 9) { ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { Circle().fill(Color(hex: UInt32($0))).frame(width: 13, height: 13) } }
                    .padding(.leading, 20)
                    .padding(.top, 20.5)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.13), lineWidth: 1))
    }
}

/// O app no lugar dele: a ilha em cima, o item na barra, o menu aberto e a janela.
private struct Desktop<Window: View>: View {
    @ObservedObject var model: AppModel
    let moment: Moment
    @ViewBuilder let window: Window

    var body: some View {
        ZStack(alignment: .topLeading) {
            Wallpaper(window: CGRect(x: 60, y: 260, width: 880, height: 550))
            Color.black.opacity(0.28).frame(height: 34)
            HStack(spacing: 22) {
                ForEach(AppLanguage.current == .portuguese ? ["Editor", "Arquivo", "Editar", "Ver"] : ["Editor", "File", "Edit", "View"], id: \.self) { Text(verbatim: $0).font(OkFont.text(13.5, $0 == "Editor" ? 700 : 500)) }
                Spacer()
                MenuBarItem(items: model.surfaceItems(.bar, lanes: model.lanes(now: moment.now)), setup: model.display.bar, moment: moment, onDarkBar: true,
                            tone: { model.tone($0.lane.id, left: nil, .dark) })
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.17)))
                Image(systemName: "wifi").font(.system(size: 14, weight: .medium))
                Image(systemName: "battery.75percent").font(.system(size: 17))
                Text(verbatim: "\(moment.calendarDay(moment.now))  \(moment.clock(moment.now))").font(OkFont.text(13.5, 500))
            }
            .foregroundStyle(.white.opacity(0.94))
            .padding(.horizontal, 22)
            .frame(height: 34)
            IslandPill(appModel: model, moment: moment).frame(maxWidth: .infinity)
            window.shadow(color: .black.opacity(0.5), radius: 34, y: 18).offset(x: 36, y: 84)
            menu.offset(x: 1210, y: 46)
        }
    }

    private var menu: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return MenuView(appModel: model, fixedNow: moment.now)
            .frame(width: MenuView.size.width, height: MenuView.size.height)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.13), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: 26, y: 14)
    }
}
