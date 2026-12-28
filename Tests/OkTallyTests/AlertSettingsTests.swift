import XCTest
@testable import OkTally

@MainActor
final class AlertSettingsTests: XCTestCase {
    func testOldStepsBecomeTwoCuts() {
        XCTAssertTrue(AlertSettings.cuts([0.7, 0.9, 1.0]) == (30, 10))
        XCTAssertTrue(AlertSettings.cuts([0.5, 0.7, 0.8, 0.9, 1.0]) == (30, 10))
        XCTAssertTrue(AlertSettings.cuts([0.5, 0.8, 1.0]) == (20, 50) || AlertSettings.cuts([0.5, 0.8, 1.0]) == (50, 20))
        XCTAssertTrue(AlertSettings.cuts([0.5]) == (50, 10))
        XCTAssertTrue(AlertSettings.cuts([]) == (30, 10))
        XCTAssertTrue(AlertSettings.cuts([1.0]) == (30, 10))
        for thresholds in [[0.5, 0.8], [0.9, 0.95], [0.1, 0.2], [0.97]] as [[Double]] {
            let cuts = AlertSettings.cuts(thresholds)
            XCTAssertGreaterThan(cuts.first, cuts.last, "\(thresholds)")
        }
    }

    func testTheCutsNeverCross() {
        let settings = AlertSettings(preferences: PreferencesStore(store: UserDefaults.forTest()))
        settings.setFirstCut(5)
        XCTAssertTrue(settings.cuts == (13, 10))
        settings.setLastCut(40)
        XCTAssertTrue(settings.cuts == (13, 10))
        settings.setLastCut(-4)
        XCTAssertTrue(settings.cuts == (13, 1))
    }

    func testChoicesSurviveARelaunch() {
        let defaults = UserDefaults.forTest()
        let settings = AlertSettings(preferences: PreferencesStore(store: defaults))
        settings.toggle(.spare)
        settings.toggle(.low)
        settings.toggleMute(.pace, "claude")
        settings.setFirstCut(40)
        let again = AlertSettings(preferences: PreferencesStore(store: defaults))
        XCTAssertEqual(again.isOn, [.pace, .back, .balance, .signedOut, .spare])
        XCTAssertFalse(again.allows(.pace, "claude"))
        XCTAssertTrue(again.allows(.pace, "codex"))
        XCTAssertTrue(again.cuts == (40, 10))
        XCTAssertEqual(PreferencesStore(store: defaults).alertPercentThresholds, [0.6, 0.9, 1])
    }

    func testWhoHadAlertsOffKeepsThemOff() {
        let store = PreferencesStore(store: UserDefaults.forTest())
        store.alertsEnabled = false
        XCTAssertEqual(store.alertKinds, [])
        store.alertsEnabled = true
        store.warnsBeforeRunningOut = false
        XCTAssertFalse(store.alertKinds.contains(.pace))
        XCTAssertTrue(store.alertKinds.contains(.low))
    }

    func testARemovedAccountLeavesNoMute() {
        let settings = AlertSettings(preferences: PreferencesStore(store: UserDefaults.forTest()))
        settings.toggleMute(.pace, "codex")
        settings.toggleMute(.pace, "codex#d11ebc")
        settings.forget(["codex"])
        XCTAssertFalse(settings.isMuted(.pace, "codex"))
        XCTAssertTrue(settings.isMuted(.pace, "codex#d11ebc"))
    }
}
