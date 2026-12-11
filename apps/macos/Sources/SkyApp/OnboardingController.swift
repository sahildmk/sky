import AppKit
import KeyboardShortcuts
import Observation
import OSLog
import SkyCore
import SwiftUI

/// A step of the welcome tour, declared in the order the tour shows them.
enum OnboardingStep: Equatable, CaseIterable {
    case welcome
    /// Waits for the person to take a screenshot.
    case capture
    /// Waits for the pointer to fan out the stack on the shelf.
    case shelf
    /// Waits for a screenshot to be opened in the preview and closed again.
    case preview
    /// Waits for the shelf to be brought back after it hides.
    case recall
    /// Shows the name Sky gave the screenshot taken during the tour.
    case named
    case ready

    /// Where the step's card sits on the main display.
    enum Placement { case center, bottom, underShelf }

    var placement: Placement {
        switch self {
        case .welcome, .named, .ready: .center
        case .capture, .recall: .bottom
        case .shelf, .preview: .underShelf
        }
    }

    /// The step waits for the person to do something on the desktop, rather
    /// than for a button. Its card leaves keyboard focus with the app in front.
    var waitsForAction: Bool {
        switch self {
        case .capture, .shelf, .preview, .recall: true
        case .welcome, .named, .ready: false
        }
    }
}

/// The screenshot taken during the tour, and the name Sky gave it.
struct TourScreenshot: Equatable {
    let path: String
    let createdAt: Date
    let originalName: String
    var currentName: String

    var wasRenamed: Bool { currentName != originalName }

    /// Named with only its date and time, such as
    /// `screenshot-2026-12-10-09-41-07.png`, because no description was made.
    var hasDateOnlyName: Bool {
        currentName.wholeMatch(of: /screenshot-\d{4}(-\d{2}){5}(-\d+)?\.[^.]+/) != nil
    }
}

/// What the tour is showing. The controller writes it; `OnboardingView` draws it.
@MainActor
@Observable
final class OnboardingState {
    var step: OnboardingStep = .welcome
    /// Every step this run of the tour will show, for the progress dots.
    var plan: [OnboardingStep] = []
    var isShown = false
    /// The current step's action has happened; its card confirms it before moving on.
    var didSucceed = false
    var screenshot: TourScreenshot?
    /// The shortcut that brings the shelf down, split into keys, such as
    /// ["⌃", "⇧", "3"]. Empty when no shortcut is set.
    var shelfShortcutKeys: [String] = ["⌃", "⇧", "3"]
    /// Resting the pointer at the top edge brings the shelf down.
    var revealsAtTopEdge = true
    /// This Mac can describe screenshots with Apple Intelligence.
    var canDescribeScreenshots = true
    /// macOS holds each new screenshot back while its floating thumbnail shows.
    var showsFloatingThumbnail = true
    var opensAtLogin = false
}

enum OnboardingAction {
    case next
    case skipStep
    case endTour
    case setOpensAtLogin(Bool)
    case setShowsFloatingThumbnail(Bool)
    /// The person recorded a different shortcut for the shelf.
    case shortcutChanged
}

/// The shelf and preview state the tour waits on.
struct ShelfActivity: Equatable, Sendable {
    var isPresented = false
    var isExpanded = false
    var isPreviewOpen = false
}

/// Runs the welcome tour: a card on the desktop that asks the person to take
/// a screenshot and use the real shelf, and moves on as they do each thing.
@MainActor
final class OnboardingController {
    private static let completedKey = "onboardingCompleted"
    private static let log = Logger(subsystem: "com.sahildmk.sky", category: "onboarding")
    /// How long a card shows its tick before the next step.
    private static let successPause: Duration = .milliseconds(850)

    /// The tour has been finished or skipped, so it doesn't open at launch.
    static var hasCompleted: Bool {
        get { UserDefaults.standard.bool(forKey: completedKey) }
        set { UserDefaults.standard.set(newValue, forKey: completedKey) }
    }

    let state = OnboardingState()
    private let shelf: ShelfController
    private let preview: PreviewController
    private let panel = OnboardingPanel()
    private lazy var hostingView = FirstClickHostingView(rootView: OnboardingView(state: state) { [weak self] action in
        self?.perform(action)
    })
    private var observation: Task<Void, Never>?
    private var transition: Task<Void, Never>?
    private var activity = ShelfActivity()
    private var isRunning = false
    private var skippedCapture = false
    /// The shelf has been seen hidden since the recall step began, or since
    /// a new screenshot last brought it down.
    private var sawShelfHidden = false
    /// The preview has been seen open during the preview step.
    private var sawPreviewOpen = false

    init(shelf: ShelfController, preview: PreviewController) {
        self.shelf = shelf
        self.preview = preview
        panel.contentView = hostingView
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isRunning else { return }
                self.placePanel(for: self.state.step)
            }
        }
    }

    func start() {
        isRunning = true
        skippedCapture = false
        state.screenshot = nil
        refreshSettings()
        observeShelf()
        show(.welcome)
    }

    // MARK: Events from the app

    /// A new screenshot was saved.
    func screenshotArrived(_ record: ScreenshotRecord) {
        guard isRunning else { return }
        switch state.step {
        case .capture:
            // ⇧⌘3 saves one file per display, a moment apart. Follow the
            // newest, which is the one that goes on the clipboard.
            if let current = state.screenshot, current.createdAt > record.createdAt { return }
            let name = record.url.lastPathComponent
            state.screenshot = TourScreenshot(path: record.path, createdAt: record.createdAt, originalName: name, currentName: name)
            guard !state.didSucceed else { return }
            // Keep the shelf down while the card points at it.
            shelf.isHeldOpen = true
            succeed()
        case .recall:
            // A new screenshot brings the shelf down too; that isn't the
            // person bringing it back, so wait for it to hide again.
            sawShelfHidden = false
        default:
            break
        }
    }

    func screenshotRenamed(from old: ScreenshotRecord, to new: ScreenshotRecord) {
        guard isRunning, var screenshot = state.screenshot, screenshot.path == old.path else { return }
        screenshot = TourScreenshot(
            path: new.path, createdAt: screenshot.createdAt,
            originalName: screenshot.originalName, currentName: new.url.lastPathComponent
        )
        state.screenshot = screenshot
    }

    // MARK: Steps

    /// The steps this run will show. The name step is counted while naming is
    /// on, and passed over at the time if the screenshot hasn't been renamed.
    private var plan: [OnboardingStep] {
        OnboardingStep.allCases.filter { step in
            switch step {
            case .shelf, .preview: !skippedCapture
            case .named: !skippedCapture && NewScreenshotNaming.isEnabled
            case .welcome, .capture, .recall, .ready: true
            }
        }
    }

    private func perform(_ action: OnboardingAction) {
        switch action {
        case .next:
            advance()
        case .skipStep:
            if state.step == .capture { skippedCapture = true }
            advance()
        case .endTour:
            finish()
        case .setOpensAtLogin(let isOn):
            OpenAtLogin.set(isOn)
            refreshSettings()
        case .setShowsFloatingThumbnail(let isShown):
            FloatingThumbnail.isShown = isShown
            refreshSettings()
        case .shortcutChanged:
            refreshSettings()
        }
    }

    /// Moves to the next step in the plan, by tour order, so a step that has
    /// since left the plan (naming turned off mid-tour) still leads on.
    private func advance() {
        let order = OnboardingStep.allCases
        guard let current = order.firstIndex(of: state.step) else { return finish() }
        let upcoming = plan.filter { step in
            guard let index = order.firstIndex(of: step), index > current else { return false }
            return step != .named || state.screenshot?.wasRenamed == true
        }
        guard let next = upcoming.first else { return finish() }
        show(next)
    }

    /// Marks the current step done, shows the tick, then moves on.
    private func succeed() {
        let step = state.step
        Self.log.debug("Step done: \(String(describing: step), privacy: .public)")
        withAnimation(Motion.hover) { state.didSucceed = true }
        transition?.cancel()
        transition = Task { @MainActor in
            try? await Task.sleep(for: Self.successPause)
            guard !Task.isCancelled, self.isRunning, self.state.step == step else { return }
            self.advance()
        }
    }

    /// Fades the current card out, moves the panel to where `step` belongs and fades its card in.
    private func show(_ step: OnboardingStep) {
        transition?.cancel()
        let wasShown = state.isShown
        state.isShown = false
        transition = Task { @MainActor in
            if wasShown {
                try? await Task.sleep(for: .seconds(Motion.onboardingOutDuration))
                guard !Task.isCancelled else { return }
            }
            self.enter(step)
        }
    }

    private func enter(_ step: OnboardingStep) {
        Self.log.debug("Step shown: \(String(describing: step), privacy: .public)")
        withoutAnimation {
            state.step = step
            state.plan = plan
            state.didSucceed = false
        }
        refreshSettings()
        sawShelfHidden = false
        sawPreviewOpen = false

        switch step {
        case .shelf, .preview:
            shelf.isHeldOpen = true
            if !shelf.isPresented { shelf.show() }
        case .recall:
            // Put the shelf away so the person can bring it back themselves.
            shelf.isHeldOpen = false
            if shelf.isPresented { shelf.hide() }
        case .welcome, .capture, .named, .ready:
            shelf.isHeldOpen = false
        }

        placePanel(for: step)
        // The card takes keyboard focus, and Return and Esc with it, only once
        // it is clicked, so typing meant for the app in front never presses
        // its buttons. A step that waits on the desktop gives focus back to
        // that app: a nonactivating panel that goes off screen hands it back.
        if step.waitsForAction, panel.isKeyWindow { panel.orderOut(nil) }
        panel.orderFrontRegardless()
        state.isShown = true
        shelfActivityChanged(activity)
    }

    private func finish() {
        Self.log.debug("Tour ended at \(String(describing: self.state.step), privacy: .public)")
        transition?.cancel()
        isRunning = false
        Self.hasCompleted = true
        observation?.cancel()
        observation = nil
        shelf.isHeldOpen = false
        state.isShown = false
        transition = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Motion.onboardingOutDuration))
            guard !Task.isCancelled, !self.isRunning else { return }
            self.panel.orderOut(nil)
        }
    }

    private func refreshSettings() {
        state.shelfShortcutKeys = Self.keys(in: KeyboardShortcuts.getShortcut(for: .toggleShelf)?.description ?? "")
        state.revealsAtTopEdge = shelf.revealsAtTopEdge
        state.canDescribeScreenshots = NewScreenshotNaming.isAvailable
        state.showsFloatingThumbnail = FloatingThumbnail.isShown
        state.opensAtLogin = OpenAtLogin.isEnabled
    }

    /// "⌃⇧3" as ["⌃", "⇧", "3"]: one key per modifier symbol, then the key itself.
    nonisolated static func keys(in description: String) -> [String] {
        let modifiers: Set<Character> = ["⌃", "⌥", "⇧", "⌘", "🌐"]
        var keys: [String] = []
        var rest = Substring(description)
        while let first = rest.first, modifiers.contains(first) {
            keys.append(String(first))
            rest = rest.dropFirst()
        }
        if !rest.isEmpty { keys.append(String(rest)) }
        return keys
    }

    // MARK: Following the shelf

    private func observeShelf() {
        observation?.cancel()
        let shelfState = shelf.state
        let previewState = preview.state
        observation = Task { @MainActor [weak self] in
            let changes = Observations { @MainActor in
                ShelfActivity(
                    isPresented: shelfState.isPresented,
                    isExpanded: shelfState.isExpanded,
                    isPreviewOpen: previewState.isVisible
                )
            }
            for await activity in changes {
                guard let self, !Task.isCancelled else { return }
                self.activity = activity
                self.shelfActivityChanged(activity)
            }
        }
    }

    private func shelfActivityChanged(_ activity: ShelfActivity) {
        guard isRunning, state.isShown || sawPreviewOpen, !state.didSucceed else { return }
        switch state.step {
        case .shelf:
            if activity.isExpanded { succeed() }
        case .preview:
            if activity.isPreviewOpen, !sawPreviewOpen {
                // The preview opens in the middle of the screen; get out of its way.
                sawPreviewOpen = true
                state.isShown = false
            } else if !activity.isPreviewOpen, sawPreviewOpen {
                state.isShown = true
                succeed()
            }
        case .recall:
            if !activity.isPresented {
                sawShelfHidden = true
            } else if sawShelfHidden {
                succeed()
            }
        case .welcome, .capture, .named, .ready:
            break
        }
    }

    // MARK: Placing the card

    private func placePanel(for step: OnboardingStep) {
        guard let screen = NSScreen.screens.first else { return }
        hostingView.layoutSubtreeIfNeeded()
        let size = hostingView.fittingSize
        let visible = screen.visibleFrame
        let inset = OnboardingPanel.shadowInset
        let x = (visible.midX - size.width / 2).rounded()
        let y: CGFloat = switch step.placement {
        case .center:
            visible.midY - size.height / 2 + visible.height * 0.06
        case .bottom:
            visible.minY + 56 - inset
        case .underShelf:
            // Just below where the fanned-out row of cards ends.
            visible.maxY - Self.shelfRowBottom - size.height + inset
        }
        panel.setFrame(NSRect(x: x, y: y.rounded(), width: size.width, height: size.height), display: true)
    }

    /// How far below the top of the visible screen the expanded shelf's cards reach.
    private static let shelfRowBottom: CGFloat = {
        let metrics = ShelfLayout.Metrics.standard
        return metrics.topInset + metrics.expandedHeight + 18
    }()
}

/// The window that holds the tour's card. It floats above other apps,
/// never brings Sky to the front, and stays out of screenshots.
final class OnboardingPanel: NSPanel {
    /// Clear space around the card for its shadow.
    static let shadowInset: CGFloat = 40

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        sharingType = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
