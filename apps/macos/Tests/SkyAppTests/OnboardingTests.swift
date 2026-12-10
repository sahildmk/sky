import Foundation
import Testing
@testable import SkyApp

/// How the tour shows a shortcut as keycaps.
@Suite struct ShortcutKeycapTests {
    @Test func eachModifierIsItsOwnKey() {
        #expect(OnboardingController.keys(in: "⌃⇧3") == ["⌃", "⇧", "3"])
        #expect(OnboardingController.keys(in: "⌃⌥⇧⌘S") == ["⌃", "⌥", "⇧", "⌘", "S"])
    }

    @Test func aNamedKeyStaysWhole() {
        #expect(OnboardingController.keys(in: "⌥Space") == ["⌥", "Space"])
        #expect(OnboardingController.keys(in: "F5") == ["F5"])
    }

    @Test func noShortcutHasNoKeys() {
        #expect(OnboardingController.keys(in: "").isEmpty)
    }
}

/// Telling a name made from a description apart from a date-only one.
@Suite struct TourScreenshotNameTests {
    private func named(_ name: String) -> TourScreenshot {
        TourScreenshot(path: "/s/\(name)", createdAt: .now, originalName: "Screenshot 2026-12-10 at 9.41.07 am.png", currentName: name)
    }

    @Test func dateOnlyNamesAreRecognised() {
        #expect(named("screenshot-2026-12-10-09-41-07.png").hasDateOnlyName)
        #expect(named("screenshot-2026-12-10-09-41-07-2.png").hasDateOnlyName)
    }

    @Test func describedNamesAreNotDateOnly() {
        #expect(!named("add-expense-form-2026-12-10-09-41-07.png").hasDateOnlyName)
        #expect(!named("screenshot-of-xcode-settings-2026-12-10-09-41-07.png").hasDateOnlyName)
    }

    @Test func renamedOnlyWhenTheNameChanged() {
        #expect(named("add-expense-form-2026-12-10-09-41-07.png").wasRenamed)
        #expect(!named("Screenshot 2026-12-10 at 9.41.07 am.png").wasRenamed)
    }
}
