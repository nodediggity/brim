import BrimCore
import XCTest

final class SettingsTests: XCTestCase {
    func test_init_defaultsToTheDefaultBudgetNotificationsOnTheLogAndProbeOnTheBuiltInPredicateAndSevenDays() {
        let settings = Settings()

        XCTAssertEqual(settings.warningPercent, 60)
        XCTAssertEqual(settings.criticalPercent, 85)
        XCTAssertEqual(settings.budget, .default)
        XCTAssertTrue(settings.notificationsEnabled)
        XCTAssertTrue(settings.logSourceEnabled)
        XCTAssertTrue(settings.probeSourceEnabled)
        XCTAssertNil(settings.predicateOverride)
        XCTAssertEqual(settings.retentionDays, 7)
        XCTAssertEqual(settings.retention, Retention())
        XCTAssertFalse(settings.captureText)
    }

    func test_init_keepsThresholdsWithWarningAboveZeroBelowCriticalAndCriticalAtMostAHundred() {
        let settings = Settings(warningPercent: 30, criticalPercent: 100)

        XCTAssertEqual(settings.warningPercent, 30)
        XCTAssertEqual(settings.criticalPercent, 100)
        XCTAssertEqual(settings.budget, ContextBudget(warning: 0.30, critical: 1.0))
    }

    func test_init_resetsBothThresholdsWhenEitherIsOutOfItsRangeOrTheyDontMakeABudget() {
        let rejected: [(warning: Int, critical: Int)] = [(0, 50), (70, 70), (90, 80), (50, 105), (-5, 50), (10, 20), (29, 50), (96, 99)]

        for pair in rejected {
            let settings = Settings(warningPercent: pair.warning, criticalPercent: pair.critical)
            XCTAssertEqual(settings.warningPercent, 60, "\(pair)")
            XCTAssertEqual(settings.criticalPercent, 85, "\(pair)")
        }
    }

    func test_init_clampsRetentionToOneToNinetyDays() {
        XCTAssertEqual(Settings(retentionDays: 0).retentionDays, 1)
        XCTAssertEqual(Settings(retentionDays: -3).retentionDays, 1)
        XCTAssertEqual(Settings(retentionDays: 90).retentionDays, 90)
        XCTAssertEqual(Settings(retentionDays: 91).retentionDays, 90)
        XCTAssertEqual(Settings(retentionDays: 30).retention, Retention(days: 30))
    }

    func test_setRetentionDays_keepsThemWithinOneToNinety() {
        var settings = Settings()

        settings.setRetentionDays(30)
        XCTAssertEqual(settings.retentionDays, 30)

        settings.setRetentionDays(0)
        XCTAssertEqual(settings.retentionDays, 1)

        settings.setRetentionDays(91)
        XCTAssertEqual(settings.retentionDays, 90)
    }

    func test_setNotificationsEnabled_turnsNotificationsOffAndOn() {
        var settings = Settings()

        settings.setNotificationsEnabled(false)
        XCTAssertFalse(settings.notificationsEnabled)

        settings.setNotificationsEnabled(true)
        XCTAssertTrue(settings.notificationsEnabled)
    }

    func test_setLogSourceEnabled_turnsTheLogOffAndOn() {
        var settings = Settings()

        settings.setLogSourceEnabled(false)
        XCTAssertFalse(settings.logSourceEnabled)

        settings.setLogSourceEnabled(true)
        XCTAssertTrue(settings.logSourceEnabled)
    }

    func test_setProbeSourceEnabled_turnsTheProbeOffAndOn() {
        var settings = Settings()

        settings.setProbeSourceEnabled(false)
        XCTAssertFalse(settings.probeSourceEnabled)

        settings.setProbeSourceEnabled(true)
        XCTAssertTrue(settings.probeSourceEnabled)
    }

    func test_setCaptureText_turnsTextCaptureOnAndOff() {
        var settings = Settings()

        settings.setCaptureText(true)
        XCTAssertTrue(settings.captureText)

        settings.setCaptureText(false)
        XCTAssertFalse(settings.captureText)
        XCTAssertTrue(Settings(captureText: true).captureText)
    }

    func test_setPredicateOverride_keepsItAsInitDoes() {
        var settings = Settings()

        settings.setPredicateOverride(" subsystem == \"x\" ")
        XCTAssertEqual(settings.predicateOverride, "subsystem == \"x\"")

        settings.setPredicateOverride(LogStreamCommand.defaultPredicate)
        XCTAssertNil(settings.predicateOverride)
    }

    func test_init_keepsAPredicateTrimmed() {
        XCTAssertEqual(Settings(predicateOverride: "  subsystem == \"x\"\n").predicateOverride, "subsystem == \"x\"")
    }

    func test_init_keepsNoPredicateWhenItIsBlankOrTheDefault() {
        XCTAssertNil(Settings(predicateOverride: " \n").predicateOverride)
        XCTAssertNil(Settings(predicateOverride: " \(LogStreamCommand.defaultPredicate) ").predicateOverride)
    }
}

final class SettingsThresholdTests: XCTestCase {
    func test_setWarning_keepsItWithinThirtyToNinetyFive() {
        var settings = Settings()

        settings.setWarning(20)
        XCTAssertEqual(settings.warningPercent, 30)

        settings.setWarning(50)
        XCTAssertEqual(settings.warningPercent, 50)
        XCTAssertEqual(settings.criticalPercent, 85)
    }

    func test_setWarning_atOrAboveCriticalPushesCriticalFiveAbove() {
        var settings = Settings()

        settings.setWarning(85)
        XCTAssertEqual(settings.warningPercent, 85)
        XCTAssertEqual(settings.criticalPercent, 90)

        settings.setWarning(100)
        XCTAssertEqual(settings.warningPercent, 95)
        XCTAssertEqual(settings.criticalPercent, 100)
    }

    func test_setCritical_keepsItWithinThirtyFiveToAHundred() {
        var settings = Settings()

        settings.setCritical(110)
        XCTAssertEqual(settings.criticalPercent, 100)

        settings.setCritical(70)
        XCTAssertEqual(settings.criticalPercent, 70)
        XCTAssertEqual(settings.warningPercent, 60)
    }

    func test_setCritical_atOrBelowWarningPushesWarningFiveBelow() {
        var settings = Settings()

        settings.setCritical(60)
        XCTAssertEqual(settings.criticalPercent, 60)
        XCTAssertEqual(settings.warningPercent, 55)

        settings.setCritical(20)
        XCTAssertEqual(settings.criticalPercent, 35)
        XCTAssertEqual(settings.warningPercent, 30)
    }

    func test_restoreDefaultThresholds_setsBothAndKeepsTheRest() {
        var settings = Settings(
            warningPercent: 40, criticalPercent: 50, notificationsEnabled: false, logSourceEnabled: false, probeSourceEnabled: false,
            retentionDays: 30)

        settings.restoreDefaultThresholds()

        XCTAssertEqual(settings, Settings(notificationsEnabled: false, logSourceEnabled: false, probeSourceEnabled: false, retentionDays: 30))
    }
}
