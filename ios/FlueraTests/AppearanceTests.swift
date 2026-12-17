import SwiftUI
import XCTest
@testable import Fluera

final class AppearanceTests: XCTestCase {
    func testThemeFollowsSystemUnlessExplicitlySelected() {
        XCTAssertNil(FlueraTheme.system.scheme)
        XCTAssertEqual(FlueraTheme.light.scheme, .light)
        XCTAssertEqual(FlueraTheme.dark.scheme, .dark)
        for theme in FlueraTheme.allCases {
            XCTAssertEqual(FlueraTheme(rawValue: theme.rawValue), theme)
        }
    }

    func testInstalledIconsMatchPicker() throws {
        let icons = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
        let alternate = try XCTUnwrap(icons["CFBundleAlternateIcons"] as? [String: Any])
        XCTAssertNotNil(icons["CFBundlePrimaryIcon"])
        XCTAssertEqual(Set(alternate.keys), Set(FlueraIcon.allCases.compactMap(\.alternateName)))
        XCTAssertNil(FlueraIcon.sky.alternateName)
        for icon in FlueraIcon.allCases {
            XCTAssertEqual(FlueraIcon(alternateName: icon.alternateName), icon)
        }
    }

    @MainActor
    func testProfileNoticesRequireSuccessfulResponse() {
        let presenter = ProfilePresenter(accountDeletionAvailable: false)
        var received: [ProfileNotice] = []
        let subscription = presenter.notices.sink { received.append($0) }
        defer { subscription.cancel() }
        presenter.present(.loaded(name: "Ana", hasProfile: false))
        presenter.present(.failed(.save))
        XCTAssertTrue(received.isEmpty)
        presenter.present(.saved(name: "Ana"))
        presenter.present(.saved(name: "Maria"))
        presenter.present(.failed(.delete))
        XCTAssertEqual(received, [.created, .saved])
        presenter.present(.deleted)
        XCTAssertEqual(received, [.created, .saved, .deleted])
    }
}
