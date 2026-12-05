import Foundation
import Testing
@testable import Option1Core

@Suite("ResultPanelDismissPolicyTests")
struct ResultPanelDismissPolicyTests {
    @Test("Bare Esc dismisses panel when no popup menu is open")
    func bareEscapeDismissesWhenNoPopUpMenu() {
        #expect(
            ResultPanelDismissPolicy.shouldDismissOnKeyDown(
                keyCode: ResultPanelDismissPolicy.escapeKeyCode,
                hasActiveModifiers: false,
                hasVisiblePopUpMenu: false
            ) == true
        )
    }

    @Test("Modified Esc, non-Esc keys, and Esc with open popup menu do not dismiss panel")
    func guardedKeyDownsDoNotDismiss() {
        #expect(
            ResultPanelDismissPolicy.shouldDismissOnKeyDown(
                keyCode: ResultPanelDismissPolicy.escapeKeyCode,
                hasActiveModifiers: true,
                hasVisiblePopUpMenu: false
            ) == false
        )
        #expect(
            ResultPanelDismissPolicy.shouldDismissOnKeyDown(
                keyCode: ResultPanelDismissPolicy.escapeKeyCode,
                hasActiveModifiers: false,
                hasVisiblePopUpMenu: true
            ) == false
        )
        #expect(
            ResultPanelDismissPolicy.shouldDismissOnKeyDown(
                keyCode: 36, // Return
                hasActiveModifiers: false,
                hasVisiblePopUpMenu: false
            ) == false
        )
    }

    @Test("Clicks inside panel or visible popup menu do not dismiss, external clicks dismiss")
    func clickDismissRespectsPanelAndPopUpMenuBounds() {
        let panel = ScreenRect(x: 100, y: 100, width: 412, height: 220)
        let menu = ScreenRect(x: 240, y: 20, width: 160, height: 140)

        // Click inside panel
        #expect(
            ResultPanelDismissPolicy.shouldDismissOnClick(
                at: ScreenPoint(x: 150, y: 150),
                panelFrame: panel,
                clickedPopUpMenuWindow: false,
                visiblePopUpMenuFrames: []
            ) == false
        )

        // Click on popup menu item outside panel frame
        #expect(
            ResultPanelDismissPolicy.shouldDismissOnClick(
                at: ScreenPoint(x: 280, y: 60),
                panelFrame: panel,
                clickedPopUpMenuWindow: false,
                visiblePopUpMenuFrames: [menu]
            ) == false
        )

        // Local click already targeting a popup menu window
        #expect(
            ResultPanelDismissPolicy.shouldDismissOnClick(
                at: ScreenPoint(x: 10, y: 10),
                panelFrame: panel,
                clickedPopUpMenuWindow: true,
                visiblePopUpMenuFrames: []
            ) == false
        )

        // Click outside panel and outside popup menu
        #expect(
            ResultPanelDismissPolicy.shouldDismissOnClick(
                at: ScreenPoint(x: 50, y: 50),
                panelFrame: panel,
                clickedPopUpMenuWindow: false,
                visiblePopUpMenuFrames: [menu]
            ) == true
        )
    }
}
