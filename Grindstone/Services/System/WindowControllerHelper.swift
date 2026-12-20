import AppKit
import SwiftUI

/// Pure layout helper for positioning secondary windows adjacent to the main window:
/// places the window to the left of the anchor window when room allows, flipping to the
/// right if there isn't enough room on the left, top-aligned and clamped to `visibleFrame`.
enum SecondaryWindowPlacement {
    static func adjacentOrigin(
        for windowSize: NSSize,
        relativeTo anchorFrame: NSRect,
        in visibleFrame: NSRect,
        existingOrigins: [NSPoint] = [],
        gap: CGFloat = 12,
        cascadeStep: CGFloat = 24
    ) -> NSPoint {
        let leftX = anchorFrame.minX - gap - windowSize.width
        let rightX = anchorFrame.maxX + gap
        let fitsOnLeft = leftX >= visibleFrame.minX
        let fitsOnRight = rightX + windowSize.width <= visibleFrame.maxX

        let placedOnLeft: Bool
        var x: CGFloat
        if fitsOnLeft {
            x = leftX
            placedOnLeft = true
        } else if fitsOnRight {
            x = rightX
            placedOnLeft = false
        } else {
            let spaceLeft = anchorFrame.minX - visibleFrame.minX
            let spaceRight = visibleFrame.maxX - anchorFrame.maxX
            if spaceLeft >= spaceRight {
                x = visibleFrame.minX
                placedOnLeft = true
            } else {
                x = max(visibleFrame.minX, visibleFrame.maxX - windowSize.width)
                placedOnLeft = false
            }
        }

        var y = anchorFrame.maxY - windowSize.height
        var candidate = clamp(origin: NSPoint(x: x, y: y), size: windowSize, in: visibleFrame)

        // Gently cascade if another secondary window is already open at the exact same spot.
        let stepX: CGFloat = placedOnLeft ? -cascadeStep : cascadeStep
        for _ in 0..<6 {
            let collides = existingOrigins.contains { existing in
                abs(existing.x - candidate.x) < 6 && abs(existing.y - candidate.y) < 6
            }
            guard collides else { break }
            x = candidate.x + stepX
            y = candidate.y - cascadeStep
            let next = clamp(origin: NSPoint(x: x, y: y), size: windowSize, in: visibleFrame)
            if next == candidate { break }
            candidate = next
        }

        return candidate
    }

    private static func clamp(origin: NSPoint, size: NSSize, in visibleFrame: NSRect) -> NSPoint {
        let maxX = max(visibleFrame.minX, visibleFrame.maxX - size.width)
        let maxY = max(visibleFrame.minY, visibleFrame.maxY - size.height)
        return NSPoint(
            x: min(max(origin.x, visibleFrame.minX), maxX),
            y: min(max(origin.y, visibleFrame.minY), maxY)
        )
    }

    /// Computes the resized main window frame when expanding/collapsing the right-hand Tasks pane,
    /// keeping the right edge anchored so the top-right sticky sidebar never drifts off-screen.
    static func resizedFrameForSidePane(
        currentFrame: NSRect,
        visibleFrame: NSRect,
        isExpanding: Bool,
        paneWidth: CGFloat = 340,
        minCollapsedWidth: CGFloat = 360
    ) -> NSRect {
        let delta = isExpanding ? paneWidth : -paneWidth
        let minWidth = isExpanding ? (minCollapsedWidth + 280) : minCollapsedWidth
        let targetWidth = min(visibleFrame.width, max(minWidth, currentFrame.width + delta))
        let widthChange = targetWidth - currentFrame.width

        // Keep right edge anchored so expanding grows leftward and collapsing shrinks rightward.
        var newX = currentFrame.origin.x - widthChange
        let maxX = max(visibleFrame.minX, visibleFrame.maxX - targetWidth)
        newX = min(max(newX, visibleFrame.minX), maxX)

        return NSRect(
            x: newX,
            y: currentFrame.origin.y,
            width: targetWidth,
            height: currentFrame.height
        )
    }
}

/// Controls the main Grindstone NSWindow's always-on-top level, Spaces visibility,
/// initial top-right screen placement, global Show/Hide toggling, and adjacent placement
/// for secondary windows.
@MainActor
final class MainWindowController {
    private weak var window: NSWindow?
    private var hasPositionedInitially = false
    private var currentAlwaysOnTop: Bool = true

    func attach(window: NSWindow, alwaysOnTop: Bool) {
        let isNewWindow = self.window !== window
        if isNewWindow {
            self.window = window
            configureAppearance(of: window)
            applyAlwaysOnTop(alwaysOnTop, force: true)
            if !hasPositionedInitially {
                hasPositionedInitially = true
                positionTopRight(window: window)
            }
        } else if alwaysOnTop != currentAlwaysOnTop {
            applyAlwaysOnTop(alwaysOnTop, force: false)
        }
    }

    func applyAlwaysOnTop(_ enabled: Bool, force: Bool = false) {
        guard force || enabled != currentAlwaysOnTop else { return }
        currentAlwaysOnTop = enabled
        guard let window else { return }
        window.level = enabled ? .floating : .normal
        window.collectionBehavior = enabled
            ? [.canJoinAllSpaces, .fullScreenAuxiliary]
            : [.managed]
    }

    func adjustWidthForTasksPane(visible: Bool, paneWidth: CGFloat = 340) {
        guard let window else { return }
        guard let screen = window.screen ?? NSScreen.main else { return }
        let targetFrame = SecondaryWindowPlacement.resizedFrameForSidePane(
            currentFrame: window.frame,
            visibleFrame: screen.visibleFrame,
            isExpanding: visible,
            paneWidth: paneWidth
        )
        window.setFrame(targetFrame, display: true, animate: true)
    }

    func toggleVisibility() {
        guard let window else {
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        if window.isVisible && !window.isMiniaturized && NSApp.isActive {
            window.orderOut(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    /// Positions a newly opened secondary window to the left of the main window,
    /// flipping to the right if there is not enough room on the left.
    func positionSecondaryWindow(_ secondaryWindow: NSWindow) {
        guard let anchorWindow = window, anchorWindow !== secondaryWindow else { return }
        guard let screen = anchorWindow.screen ?? secondaryWindow.screen ?? NSScreen.main else { return }

        let existingOrigins = NSApp.windows
            .filter { $0 !== secondaryWindow && $0 !== anchorWindow && $0.isVisible && $0.canBecomeKey }
            .map(\.frame.origin)

        let origin = SecondaryWindowPlacement.adjacentOrigin(
            for: secondaryWindow.frame.size,
            relativeTo: anchorWindow.frame,
            in: screen.visibleFrame,
            existingOrigins: existingOrigins
        )
        secondaryWindow.setFrameOrigin(origin)
    }

    private func configureAppearance(of window: NSWindow) {
        // Keep background dragging disabled so drag-to-create and block dragging on the Planner
        // never accidentally drag the window itself.
        window.isMovableByWindowBackground = false
    }

    private func positionTopRight(window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let visibleFrame = screen.visibleFrame
        let inset: CGFloat = 18
        var frame = window.frame
        frame.size.height = min(frame.size.height, visibleFrame.height - inset * 2)
        frame.origin = NSPoint(
            x: visibleFrame.maxX - frame.size.width - inset,
            y: visibleFrame.maxY - frame.size.height - inset
        )
        window.setFrame(frame, display: true)
    }
}

/// Invisible NSView bridge that passes the enclosing NSWindow to MainWindowController.
struct MainWindowAccessor: NSViewRepresentable {
    let controller: MainWindowController
    let alwaysOnTop: Bool

    func makeNSView(context: Context) -> NSView {
        let view = WindowObservingView()
        view.onAttach = { [controller] window in
            Task { @MainActor in
                controller.attach(window: window, alwaysOnTop: alwaysOnTop)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let window = nsView.window {
            controller.attach(window: window, alwaysOnTop: alwaysOnTop)
        }
    }

    private final class WindowObservingView: NSView {
        var onAttach: ((NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                onAttach?(window)
            }
        }
    }
}

/// Invisible NSView bridge that positions a secondary window adjacent to the main window
/// whenever it opens (including when a singleton window like Past Reports or Settings reopens).
struct SecondaryWindowAccessor: NSViewRepresentable {
    let controller: MainWindowController

    func makeNSView(context: Context) -> NSView {
        let view = SecondaryWindowObservingView()
        view.controller = controller
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? SecondaryWindowObservingView else { return }
        view.controller = controller
        view.positionIfNeeded()
    }

    private final class SecondaryWindowObservingView: NSView {
        weak var controller: MainWindowController?
        private weak var lastPositionedWindow: NSWindow?
        nonisolated(unsafe) private var closeObserver: NSObjectProtocol?

        deinit {
            if let closeObserver {
                NotificationCenter.default.removeObserver(closeObserver)
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            positionIfNeeded()
        }

        func positionIfNeeded() {
            guard let window, let controller else { return }
            guard lastPositionedWindow !== window else { return }
            lastPositionedWindow = window

            if let closeObserver {
                NotificationCenter.default.removeObserver(closeObserver)
                self.closeObserver = nil
            }
            closeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.lastPositionedWindow = nil
                }
            }

            controller.positionSecondaryWindow(window)
            // Re-apply once on the next main runloop turn in case SwiftUI adjusts size
            // or applies default centering right after the window is created.
            DispatchQueue.main.async { [weak window, weak controller] in
                guard let window, let controller, window.isVisible else { return }
                controller.positionSecondaryWindow(window)
            }
        }
    }
}

extension View {
    func positionAdjacentToMainWindow(using controller: MainWindowController) -> some View {
        background(SecondaryWindowAccessor(controller: controller))
    }
}
