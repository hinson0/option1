import Foundation

public struct ScreenPoint: Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct ScreenRect: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public func contains(_ point: ScreenPoint) -> Bool {
        guard width > 0, height > 0 else { return false }
        return point.x >= x
            && point.x < (x + width)
            && point.y >= y
            && point.y < (y + height)
    }
}

/// Pure decision rules for dismissing the floating translation result panel.
public enum ResultPanelDismissPolicy {
    public static let escapeKeyCode: UInt16 = 53

    /// Dismiss only on bare Esc when no popup menu (e.g. persona selector) is currently open.
    public static func shouldDismissOnKeyDown(
        keyCode: UInt16,
        hasActiveModifiers: Bool,
        hasVisiblePopUpMenu: Bool
    ) -> Bool {
        keyCode == escapeKeyCode && !hasActiveModifiers && !hasVisiblePopUpMenu
    }

    /// Dismiss on clicks outside both the panel and any visible popup-menu window.
    public static func shouldDismissOnClick(
        at point: ScreenPoint,
        panelFrame: ScreenRect,
        clickedPopUpMenuWindow: Bool,
        visiblePopUpMenuFrames: [ScreenRect]
    ) -> Bool {
        if clickedPopUpMenuWindow {
            return false
        }
        if panelFrame.contains(point) {
            return false
        }
        if visiblePopUpMenuFrames.contains(where: { $0.contains(point) }) {
            return false
        }
        return true
    }
}
