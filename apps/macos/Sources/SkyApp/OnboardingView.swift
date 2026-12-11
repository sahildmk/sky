import KeyboardShortcuts
import SwiftUI

/// The welcome tour's card: one step at a time, on the desktop.
struct OnboardingView: View {
    let state: OnboardingState
    let perform: (OnboardingAction) -> Void

    static let cardWidth: CGFloat = 392

    var body: some View {
        VStack(spacing: 12) {
            if state.step.placement == .underShelf {
                ShelfPointer()
            }
            card
        }
        .padding(OnboardingPanel.shadowInset)
        .opacity(state.isShown ? 1 : 0)
        .scaleEffect(state.isShown ? 1 : 0.97, anchor: state.step.placement == .underShelf ? .top : .center)
        .offset(y: state.isShown ? 0 : (state.step.placement == .bottom ? 10 : -6))
        .animation(state.isShown ? Motion.onboardingIn : Motion.onboardingOut, value: state.isShown)
        .fixedSize()
    }

    private var card: some View {
        VStack(spacing: 0) {
            content
                .padding(.horizontal, 28)
                .padding(.top, 30)
                .padding(.bottom, 24)
            footer
        }
        .frame(width: Self.cardWidth)
        .skyGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if state.step != .ready {
                CloseButton { perform(.endTour) }
                    .padding(12)
            }
        }
        .shadow(color: .black.opacity(0.22), radius: 28, y: 14)
    }

    @ViewBuilder
    private var content: some View {
        switch state.step {
        case .welcome:
            StepContent(
                title: "Welcome to Sky",
                message: "A better home for your screenshots. This short tour has you try the real thing as you go."
            ) {
                AppGlyph()
            }
        case .capture:
            StepContent(
                title: "Take a screenshot",
                message: "Press ⇧⌘4 and drag over anything on screen. Sky works with the shortcuts you already use."
            ) {
                Keycaps(keys: ["⇧", "⌘", "4"], isDone: state.didSucceed)
            } status: {
                StepStatus(
                    waiting: "Waiting for a screenshot",
                    done: "Got it",
                    isDone: state.didSucceed,
                    note: state.showsFloatingThumbnail ? "macOS saves it a few seconds after you let go." : nil
                )
            }
        case .shelf:
            StepContent(
                title: "It's on your shelf",
                message: "And on your clipboard, ready to paste. Point at the stack to spread it out."
            ) {
                EmptyView()
            } status: {
                StepStatus(waiting: "Point at the stack", done: "That's your shelf", isDone: state.didSucceed)
            }
        case .preview:
            StepContent(
                title: "Take a closer look",
                message: "Click a screenshot to preview it, then press Esc to close it. You can also drag one straight into Slack, Mail or Finder."
            ) {
                EmptyView()
            } status: {
                StepStatus(waiting: "Click a screenshot", done: "Nice", isDone: state.didSucceed)
            }
        case .recall:
            StepContent(title: "Bring it back anytime", message: recallMessage) {
                if !state.shelfShortcutKeys.isEmpty {
                    Keycaps(keys: state.shelfShortcutKeys, isDone: state.didSucceed)
                }
            } status: {
                VStack(spacing: 14) {
                    StepStatus(waiting: "Try it now", done: "There it is", isDone: state.didSucceed)
                    HStack(spacing: 10) {
                        Text(state.shelfShortcutKeys.isEmpty ? "Set a shortcut" : "Prefer another shortcut?")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        KeyboardShortcuts.Recorder(for: .toggleShelf) { _ in perform(.shortcutChanged) }
                            .controlSize(.small)
                    }
                }
            }
        case .named:
            StepContent(
                title: "Named for you",
                message: namedMessage
            ) {
                if let screenshot = state.screenshot {
                    VStack(spacing: 10) {
                        RenameCard(screenshot: screenshot)
                        if !screenshot.hasDateOnlyName {
                            OnDeviceBadge()
                        }
                    }
                }
            }
        case .ready:
            StepContent(
                title: "You're all set",
                message: "Sky lives in the menu bar. Click its cloud for settings, or to take this tour again."
            ) {
                AppGlyph(symbol: "checkmark")
            } status: {
                SettingsList(state: state, perform: perform)
                    .padding(.top, 6)
            }
        }
    }

    private var recallMessage: String {
        switch (state.shelfShortcutKeys.isEmpty, state.revealsAtTopEdge) {
        case (false, true): "The shelf tucks itself away. Press the shortcut from any app, or rest the pointer at the top of your screen."
        case (false, false): "The shelf tucks itself away. Press the shortcut from any app to bring it back."
        case (true, true): "The shelf tucks itself away. Rest the pointer at the top of your screen to bring it back, or set a shortcut below."
        case (true, false): "The shelf tucks itself away. Set a shortcut below to bring it back from any app."
        }
    }

    private var namedMessage: String {
        guard state.screenshot?.hasDateOnlyName == true else {
            return "Apple Intelligence's on-device model looks at each new screenshot and names it after what it shows. Nothing is uploaded."
        }
        return state.canDescribeScreenshots
            ? "Sky renames each new screenshot after what it shows. It couldn't describe this one, so it's named with when you took it."
            : "Sky renames each new screenshot with when you took it. Turn on Apple Intelligence and it names them after what they show, on your Mac."
    }

    private var footer: some View {
        HStack {
            ProgressDots(steps: state.plan, current: state.step)
            Spacer()
            switch state.step {
            case .welcome:
                Button("Not now") { perform(.endTour) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button("Start the tour") { perform(.next) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            case .capture, .shelf, .preview, .recall:
                Button("Skip") { perform(.skipStep) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .opacity(state.didSucceed ? 0 : 1)
            case .named:
                Button("Continue") { perform(.next) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            case .ready:
                Button("Done") { perform(.endTour) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
        .frame(minHeight: 40)
    }
}

/// A step's picture, title, message and status, stacked and centred.
private struct StepContent<Hero: View, Status: View>: View {
    let title: String
    let message: String
    @ViewBuilder let hero: Hero
    @ViewBuilder let status: Status

    init(
        title: String,
        message: String,
        @ViewBuilder hero: () -> Hero,
        @ViewBuilder status: () -> Status = { EmptyView() }
    ) {
        self.title = title
        self.message = message
        self.hero = hero()
        self.status = status()
    }

    var body: some View {
        VStack(spacing: 0) {
            hero
                .padding(.bottom, 20)
            Text(title)
                .font(.system(size: 22, weight: .semibold))
                .padding(.bottom, 8)
            Text(message)
                .font(.system(size: 13.5))
                .foregroundStyle(.secondary)
                .lineSpacing(2.5)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            status
                .padding(.top, 18)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Sky's mark: a cloud on a sky-blue tile.
private struct AppGlyph: View {
    var symbol = "cloud.fill"

    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(LinearGradient(
                colors: [Color(red: 0.42, green: 0.70, blue: 1.0), Color(red: 0.16, green: 0.45, blue: 0.96)],
                startPoint: .top, endPoint: .bottom
            ))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.35), lineWidth: 1)
            }
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: symbol == "cloud.fill" ? 32 : 28, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            }
            .frame(width: 68, height: 68)
            .shadow(color: Color(red: 0.2, green: 0.5, blue: 1).opacity(0.45), radius: 18, y: 8)
    }
}

/// Keys to press, pressed in turn as a hint, and ticked off once done.
private struct Keycaps: View {
    let keys: [String]
    let isDone: Bool

    var body: some View {
        // Each key goes down in turn, then all rest together for a beat.
        PhaseAnimator(Motion.reduceMotion ? [-1] : Array(-1..<keys.count) + [-1, -1]) { pressed in
            HStack(spacing: 7) {
                ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                    Keycap(label: key, isPressed: !isDone && index <= pressed && pressed >= 0, isDone: isDone)
                }
            }
        } animation: { _ in
            .easeOut(duration: 0.16)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys.joined())
    }
}

private struct Keycap: View {
    let label: String
    let isPressed: Bool
    let isDone: Bool

    var body: some View {
        Text(label)
            .font(.system(size: 18, weight: .semibold, design: .rounded))
            .foregroundStyle(isDone ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .frame(minWidth: 44, minHeight: 44)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isDone ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(isPressed ? 0.14 : 0.07)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(.primary.opacity(isDone ? 0 : 0.12), lineWidth: 0.5)
            }
            // A lip along the bottom edge, so the key reads as raised until pressed.
            .background(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(.primary.opacity(isDone ? 0 : 0.1))
                    .offset(y: isPressed ? 0 : 2)
            }
            .offset(y: isPressed ? 2 : 0)
            .animation(Motion.hover, value: isDone)
    }
}

/// "Waiting for…" with a pulsing dot, or a tick once the step is done.
private struct StepStatus: View {
    let waiting: String
    let done: String
    let isDone: Bool
    var note: String?

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                ZStack {
                    if isDone {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white, .green)
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    } else {
                        PulsingDot()
                            .transition(.opacity)
                    }
                }
                .frame(width: 16, height: 16)
                Text(isDone ? done : waiting)
                    .contentTransition(.opacity)
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(isDone ? .primary : .secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.primary.opacity(0.06), in: Capsule())

            if let note {
                // Kept in place once done, so the card doesn't change size under the tick.
                Text(note)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .opacity(isDone ? 0 : 1)
            }
        }
    }
}

private struct PulsingDot: View {
    var body: some View {
        PhaseAnimator(Motion.reduceMotion ? [false] : [false, true]) { isUp in
            Circle()
                .fill(Color.accentColor)
                .frame(width: 7, height: 7)
                .background {
                    Circle()
                        .fill(Color.accentColor.opacity(0.35))
                        .scaleEffect(isUp ? 2.4 : 1)
                        .opacity(isUp ? 0 : 1)
                }
        } animation: { isUp in
            isUp ? .easeOut(duration: 1.1) : nil
        }
    }
}

/// The screenshot's file name before and after Sky renamed it.
private struct RenameCard: View {
    let screenshot: TourScreenshot

    var body: some View {
        VStack(spacing: 10) {
            Text(screenshot.originalName)
                .font(.system(size: 12, design: .monospaced))
                .strikethrough(color: .secondary)
                .foregroundStyle(.tertiary)
            Image(systemName: "arrow.down")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.tertiary)
            Text(screenshot.currentName)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .lineLimit(1)
        .truncationMode(.middle)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
        }
    }
}

/// Says the name came from the model on this Mac, not from a server.
private struct OnDeviceBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "apple.intelligence")
                .symbolRenderingMode(.multicolor)
            Text("Apple Intelligence")
            Text("·").foregroundStyle(.tertiary)
            Image(systemName: "lock.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
            Text("On device").foregroundStyle(.secondary)
        }
        .font(.system(size: 11.5, weight: .semibold))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.primary.opacity(0.06), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Named by Apple Intelligence, on device")
    }
}

/// The two choices worth making on day one.
private struct SettingsList: View {
    let state: OnboardingState
    let perform: (OnboardingAction) -> Void

    var body: some View {
        VStack(spacing: 0) {
            SettingRow(
                title: "Open at login",
                detail: "Keep Sky ready whenever you start your Mac.",
                isOn: Binding(get: { state.opensAtLogin }, set: { perform(.setOpensAtLogin($0)) })
            )
            Divider().padding(.leading, 14)
            SettingRow(
                title: "Skip the floating thumbnail",
                detail: "Screenshots reach the shelf straight away, without waiting for the one macOS shows.",
                isOn: Binding(get: { !state.showsFloatingThumbnail }, set: { perform(.setShowsFloatingThumbnail(!$0)) })
            )
        }
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
        }
    }
}

private struct SettingRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

/// One dot per step, the current one drawn long.
private struct ProgressDots: View {
    let steps: [OnboardingStep]
    let current: OnboardingStep

    var body: some View {
        let currentIndex = steps.firstIndex(of: current) ?? 0
        HStack(spacing: 5) {
            ForEach(Array(steps.indices), id: \.self) { index in
                Capsule()
                    .fill(.primary.opacity(index == currentIndex ? 0.75 : index < currentIndex ? 0.35 : 0.15))
                    .frame(width: index == currentIndex ? 16 : 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(currentIndex + 1) of \(steps.count)")
    }
}

/// An arrow above the card pointing up at the shelf.
private struct ShelfPointer: View {
    var body: some View {
        PhaseAnimator(Motion.reduceMotion ? [false] : [false, true]) { isUp in
            Label("Your shelf", systemImage: "arrow.up")
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .skyGlass(in: Capsule())
                .offset(y: isUp ? -5 : 0)
        } animation: { _ in
            .easeInOut(duration: 0.7)
        }
        .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
    }
}

/// The card's main button: solid accent, because Sky's windows never become
/// active and macOS greys out tinted glass in inactive windows.
private struct PrimaryButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .frame(minHeight: 32)
            .background(Capsule().fill(Color.accentColor))
            .overlay(Capsule().fill(.white.opacity(isHovered ? 0.1 : 0)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
            .shadow(color: Color.accentColor.opacity(0.35), radius: 8, y: 3)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .onHover { isHovered = $0 }
            .contentShape(Capsule())
    }
}

private struct CloseButton: View {
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(.primary.opacity(isHovered ? 0.12 : 0.06)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("End the tour")
        .accessibilityLabel("End the tour")
    }
}
