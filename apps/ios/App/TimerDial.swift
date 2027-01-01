import SwiftUI
#if os(macOS)
import AppKit
#endif

/// The time a finger turns the dial to: follows it round the face, across 12, in whole minutes.
struct DialAngle {
    static let minutes = 1...359
    /// How far past either end the finger can go and come back before the time moves again.
    private static let slack = 30.0
    private static let deadZone = 0.25

    private let start: Double
    private var position: Double
    private var turn: Double

    /// `turn` is where the finger landed, as a fraction of a full circle clockwise from 12.
    init(seconds: Int, turn: Double) {
        start = Double(seconds) / 60
        position = start
        self.turn = turn
    }

    private var longest: Int { max(Self.minutes.upperBound, Int(start)) }

    mutating func move(to turn: Double) {
        var delta = turn - self.turn
        delta -= delta.rounded()
        self.turn = turn
        position = min(max(position + delta * 60, Double(Self.minutes.lowerBound) - Self.slack), Double(longest) + Self.slack)
    }

    /// Nil until the dial has turned far enough to mean another time.
    var minutes: Int? {
        let moved = position - start
        guard abs(moved) >= Self.deadZone else { return nil }
        let nearest = position.rounded()
        let snapped = Int(moved > 0 ? max(nearest, start.rounded(.up)) : min(nearest, start.rounded(.down)))
        let allowed = min(max(snapped, Self.minutes.lowerBound), longest)
        return moved > 0 ? (Double(allowed) > start ? allowed : nil) : (Double(allowed) < start ? allowed : nil)
    }

    static func turn(at point: CGPoint, in size: CGSize) -> Double {
        let angle = atan2(point.x - size.width / 2, size.height / 2 - point.y) / (2 * .pi)
        return angle < 0 ? angle + 1 : angle
    }

    /// A minute more or less than `seconds`, or nil where that leaves the dial's range.
    static func stepped(_ seconds: Int, by step: Int) -> Int? {
        let result = seconds + step * 60
        return step > 0 ? (result <= minutes.upperBound * 60 ? result : nil) : (result > 0 ? result : nil)
    }
}

/// A slice from 12 o'clock clockwise, its rim cut in one straight facet per minute.
struct TimerWedge: Shape {
    var fraction: Double

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY), radius = min(rect.width, rect.height) / 2
        let minutes = min(max(fraction, 0), 1) * 60
        return Path { path in
            guard minutes > 0 else { return }
            path.move(to: center)
            for mark in 0...Int(minutes.rounded(.up)) { path.addLine(to: Self.point(min(Double(mark), minutes), radius: radius, center: center)) }
            path.closeSubpath()
        }
    }

    static func point(_ minute: Double, radius: Double, center: CGPoint) -> CGPoint {
        let angle = minute / 60 * 2 * .pi
        return CGPoint(x: center.x + radius * sin(angle), y: center.y - radius * cos(angle))
    }
}

/// A paper kitchen timer. Past an hour a pale disc stands under the wedge for the full turns.
struct TimerDial: View, Animatable {
    @Environment(\.appAccent) private var accent
    @Environment(\.appFontFamily) private var fontFamily
    @Environment(\.colorScheme) private var colorScheme
    var minutes: Double
    let size: CGFloat

    var animatableData: Double {
        get { minutes }
        set { minutes = newValue }
    }

    /// Room for the shadow, which falls outside the face.
    private static let bleed: CGFloat = 8
    private static let cream = Color(hex: "FFF6E6") ?? .white
    private static let ink = Color(hex: "33190B") ?? .black

    var body: some View {
        Canvas { context, _ in draw(in: context) }
            .frame(width: size + Self.bleed * 2, height: size + Self.bleed * 2)
            .padding(-Self.bleed)
    }

    private func draw(in context: GraphicsContext) {
        let dark = colorScheme == .dark
        let face = dark ? Color(hex: "3D352F") ?? .black : Self.cream
        let ink = dark ? Self.cream : Self.ink
        let well = dark ? Color(hex: "2A231F") ?? .black : Color(hex: "F1E6D7") ?? Self.cream
        let center = CGPoint(x: size / 2 + Self.bleed, y: size / 2 + Self.bleed)
        let radius = size / 2, wedgeRadius = radius * 0.7
        let unit = size / 326

        func point(_ minute: Double, _ distance: Double) -> CGPoint { TimerWedge.point(minute, radius: distance, center: center) }
        func disc(_ radius: Double, at center: CGPoint) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        func cut(_ path: Path, _ color: Color, x: Double, y: Double, shade: Double) {
            if !dark { context.fill(path.offsetBy(dx: x * unit, dy: y * unit), with: .color(Color(red: 0.1, green: 0.04, blue: 0.02).opacity(shade))) }
            context.fill(path, with: .color(color))
        }

        let rim = Path { path in
            path.addLines((0..<60).map { point(Double($0) + 0.5, radius) })
            path.closeSubpath()
        }
        cut(rim, face, x: 4, y: 5, shade: 0.2)

        for minute in 0..<60 {
            let isFive = minute.isMultiple(of: 5)
            let mark = Path { path in
                path.move(to: point(Double(minute), radius * 0.785))
                path.addLine(to: point(Double(minute), radius * (isFive ? 0.735 : 0.76)))
            }
            context.stroke(mark, with: .color(ink.opacity(isFive ? 1 : 0.45)), lineWidth: (isFive ? 3 : 1.5) * unit)
            guard isFive else { continue }
            let font = fontFamily.map { Font.custom($0, fixedSize: size * 0.06) } ?? .system(size: size * 0.06)
            context.draw(Text("\(minute)").font(font.weight(.heavy)).foregroundStyle(ink), at: point(Double(minute), radius * 0.885))
        }

        context.fill(disc(wedgeRadius, at: center), with: .color(well))
        if minutes > 60 { context.fill(disc(wedgeRadius, at: center), with: .color(accent.opacity(0.32))) }

        // A whole hour is a full disc, not an empty one.
        let shown = minutes > 0 ? minutes - 60 * ((minutes / 60).rounded(.up) - 1) : 0
        if shown > 0 {
            let wedge = TimerWedge(fraction: shown / 60).path(in: CGRect(x: center.x - wedgeRadius, y: center.y - wedgeRadius, width: wedgeRadius * 2, height: wedgeRadius * 2))
            cut(wedge, accent, x: 3, y: 4, shade: 0.24)
            if accent.contrast(with: well, in: context.environment) < 3 {
                context.stroke(wedge, with: .color(ink), style: StrokeStyle(lineWidth: 2 * unit, lineJoin: .round))
            }
            let edge = Path { path in
                path.move(to: center)
                path.addLine(to: point(shown, wedgeRadius))
            }
            context.stroke(edge, with: .color(Self.cream), lineWidth: 3 * unit)
            let knob = point(shown, wedgeRadius * 0.78)
            cut(disc(20 * unit, at: knob), .white, x: 2.5, y: 4, shade: 0.3)
            context.fill(disc(8.5 * unit, at: knob), with: .color(accent))
        }
        context.fill(disc(14.5 * unit, at: center), with: .color(ink))
    }
}

/// Sweeps the dial up to its time when it opens, while the time itself keeps counting.
private struct WindingDial: View, Animatable {
    var wound: Double
    let minutes: Double
    let size: CGFloat

    var animatableData: Double {
        get { wound }
        set { wound = newValue }
    }

    var body: some View { TimerDial(minutes: minutes * max(0, wound), size: size) }
}

struct TimerSheet: View {
    @EnvironmentObject private var timers: TimerCenter
    @Environment(\.appAccent) private var accent
    @Environment(\.appFontFamily) private var fontFamily
    @Environment(\.appearance) private var appearance
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.referenceDate) private var referenceDate
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize: CGFloat = 64

    @State private var timer: CookTimer
    /// Set on the dial but not started, so nothing counts down or rings.
    @State private var isWaiting: Bool
    @State private var wound: Double = 0
    @State private var drag: DialAngle?
    /// The timer rang under the finger, so the rest of that drag means nothing.
    @State private var dragEnded = false
    @State private var changes = 0
    @State private var steps = 0
    @GestureState private var isTouching = false
    /// What the digits and buttons need, so a low window shrinks the dial before it scrolls.
    private static let belowDial: CGFloat = 290
    #if os(macOS)
    @FocusState private var isFocused: Bool
    #endif

    init(timer: CookTimer, isWaiting: Bool = false) {
        _timer = State(initialValue: timer)
        _isWaiting = State(initialValue: isWaiting)
    }

    var body: some View {
        TimelineView(.periodic(from: timer.ticksFrom, by: 1)) { context in
            content(remaining: remaining(at: context.date))
        }
        .background(surface.ignoresSafeArea())
        #if os(macOS)
        .frame(width: 420, height: 680)
        #else
        .frame(idealWidth: 420, idealHeight: 640)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(warning == nil ? 620 : 660)])
        .presentationDragIndicator(.visible)
        .presentationSizing(.fitted)
        .presentationBackground(surface)
        #endif
        .onAppear {
            withAnimation(reduceMotion || referenceDate != nil ? nil : Motion.wind) { wound = 1 }
        }
        .onChange(of: timers.timers.contains { $0.id == timer.id }) { _, isRunning in
            if !isRunning { dismiss() }
        }
        .sensoryFeedback(trigger: drag?.minutes) { _, minutes in
            guard let minutes else { return nil }
            return minutes.isMultiple(of: 5) ? .impact(weight: .medium) : .selection
        }
        .sensoryFeedback(.success, trigger: changes)
        .sensoryFeedback(.selection, trigger: steps)
    }

    private func remaining(at date: Date) -> Int { isWaiting ? timer.duration : timer.remaining(at: referenceDate ?? date) }

    private var surface: Color {
        #if os(iOS)
        appearance.surface ?? Color(uiColor: .secondarySystemGroupedBackground)
        #else
        appearance.surface ?? Color(nsColor: .windowBackgroundColor)
        #endif
    }

    private func content(remaining: Int) -> some View {
        GeometryReader { geometry in
            let isShort = geometry.size.height < 500 && geometry.size.width > geometry.size.height
            Group {
                if isShort {
                    HStack(spacing: 32) {
                        dial(remaining, size: min(300, geometry.size.height - 48))
                        ScrollView {
                            VStack(spacing: 0) { readout(remaining); controls(remaining) }
                                .padding(.vertical, 16)
                                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                        }
                        .frame(maxWidth: 360)
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            dial(remaining, size: typeSize.isAccessibilitySize ? 240 : max(240, min(326, geometry.size.width - 60, geometry.size.height - Self.belowDial - (warning == nil ? 0 : 40))))
                                .padding(.bottom, 26)
                            readout(remaining)
                            controls(remaining)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 32)
                        .padding(.bottom, 16)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            #if os(iOS)
            .overlay(alignment: .topTrailing) {
                // A sheet that fills a phone on its side has no grabber to show the way out.
                if isShort {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .controlSize(.large)
                        .padding(16)
                }
            }
            #endif
        }
        .onChange(of: remaining == 0) { _, rang in
            if rang, isTouching { drag = nil; dragEnded = true }
        }
    }

    private func dial(_ remaining: Int, size: CGFloat) -> some View {
        let minutes = drag?.minutes.map(Double.init) ?? Double(remaining) / 60
        return WindingDial(wound: wound, minutes: minutes, size: size)
            .contentShape(Circle())
            .highPriorityGesture(turning(remaining, size: size))
            .onChange(of: isTouching) { _, touching in
                // A drag the system takes away never ends, and must not leave its time on the dial.
                if !touching { Task { drag = nil; dragEnded = false } }
            }
            #if os(macOS)
            .onScrollWheelNotch { step(by: $0) }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(keys: [.upArrow, .rightArrow]) { _ in step(by: 1); return .handled }
            .onKeyPress(keys: [.downArrow, .leftArrow]) { _ in step(by: -1); return .handled }
            .onAppear { isFocused = true }
            #endif
            .accessibilityElement()
            .accessibilityLabel("Timer")
            .accessibilityValue(remaining == 0 ? "Done" : Duration.seconds(remaining).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)) + (isWaiting ? ", not started" : ""))
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(by: 1)
                case .decrement: step(by: -1)
                @unknown default: break
                }
            }
    }

    private func turning(_ remaining: Int, size: CGFloat) -> some Gesture {
        let frame = CGSize(width: size, height: size)
        func isOverHub(_ point: CGPoint) -> Bool { hypot(point.x - size / 2, point.y - size / 2) < size * 0.09 }
        return DragGesture(minimumDistance: 0)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                guard !dragEnded, !isOverHub(value.startLocation) else { return }
                if drag == nil { drag = DialAngle(seconds: remaining, turn: DialAngle.turn(at: value.startLocation, in: frame)) }
                if !isOverHub(value.location) { drag?.move(to: DialAngle.turn(at: value.location, in: frame)) }
            }
            .onEnded { _ in
                if let minutes = drag?.minutes, change(to: minutes * 60) { changes += 1 }
                drag = nil
                dragEnded = false
            }
    }

    private func readout(_ remaining: Int) -> some View {
        let seconds = drag?.minutes.map { $0 * 60 } ?? remaining
        let size = min(clockSize, 88) * (seconds >= 3600 ? 58 / 64 : 1)
        let font = fontFamily.map { Font.custom($0, fixedSize: size) } ?? .system(size: size)
        return VStack(spacing: 8) {
            Text(seconds == 0 ? "Done" : formatTimer(seconds))
                .font(font.weight(.heavy))
                .monospacedDigit()
                .tracking(-1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityHidden(true)
            Text(timer.stepAndDish)
                .appFont(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let warning {
                Text(warning)
                    .appFont(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var warning: String? {
        if timers.isSilent { return "This timer won't ring. Allow \(timers.alarmsDenied ? "alarms" : "notifications") in Settings." }
        return timers.alarmsDenied ? "Allow alarms in Settings to ring in silent mode." : nil
    }

    @ViewBuilder
    private func controls(_ remaining: Int) -> some View {
        let isDone = remaining == 0
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { buttons(remaining) }
            VStack(spacing: 12) { buttons(remaining) }
        }
        .padding(.top, 20)
        if isWaiting {
            Button("Start Timer", action: start)
                .buttonStyle(TimerPillStyle(fill: accent, label: accent.label(in: environment)))
                .keyboardShortcut(.defaultAction)
                .padding(.top, 12)
        }
        #if os(macOS)
        HStack {
            if !isDone, !isWaiting { cancelButton }
            Spacer()
            Button("Close") { dismiss() }.keyboardShortcut(isWaiting ? .cancelAction : .defaultAction).controlSize(.large)
        }
        .padding(.top, 16)
        #else
        if !isDone, !isWaiting { cancelButton.padding(.top, 16) }
        #endif
    }

    @ViewBuilder
    private func buttons(_ remaining: Int) -> some View {
        if remaining == 0 {
            Button { step(by: 1) } label: { Label("1 min", systemImage: "plus") }
                .buttonStyle(TimerPillStyle())
                .accessibilityLabel("Add 1 minute")
            Button("Stop") { timers.cancel(timer) }
                .buttonStyle(TimerPillStyle(fill: accent, label: accent.label(in: environment)))
        } else {
            Button { step(by: -1) } label: { Label("1 min", systemImage: "minus") }
                .buttonStyle(TimerPillStyle())
                .disabled(DialAngle.stepped(remaining, by: -1) == nil)
                .accessibilityLabel("Remove 1 minute")
            Button { step(by: 1) } label: { Label("1 min", systemImage: "plus") }
                .buttonStyle(TimerPillStyle())
                .disabled(DialAngle.stepped(remaining, by: 1) == nil)
                .accessibilityLabel("Add 1 minute")
        }
    }

    private var cancelButton: some View {
        Button { timers.cancel(timer) } label: {
            Text("Cancel Timer").appFont(.body, weight: .semibold).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(accent)
    }

    private func step(by minutes: Int) {
        guard let seconds = DialAngle.stepped(remaining(at: Date()), by: minutes) else { return }
        withAnimation(reduceMotion ? nil : .snappy) {
            if change(to: seconds) { steps += 1 }
        }
    }

    private func start() {
        timer = timers.start(label: timer.label, recipeID: timer.recipeID, seconds: timer.duration, asked: timer.asked)
        isWaiting = false
        changes += 1
    }

    @discardableResult
    private func change(to seconds: Int) -> Bool {
        if isWaiting {
            timer = CookTimer(id: timer.id, label: timer.label, recipeID: timer.recipeID, duration: seconds,
                              endsAt: Date().addingTimeInterval(Double(seconds)), asked: timer.asked)
            return true
        }
        guard let changed = timers.reschedule(timer, seconds: seconds) else { return false }
        timer = changed
        return true
    }
}

private struct TimerPillStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var fill: Color?
    var label: Color = .primary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(TightLabelStyle())
            .appFont(.body, weight: .semibold)
            .lineLimit(1)
            .foregroundStyle(label)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(fill.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.well), in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
    }
}

private struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
            configuration.title
        }
    }
}

extension CookTimer {
    /// Just after each whole second is used up, so rounding can't show the same second twice.
    var ticksFrom: Date { endsAt.addingTimeInterval(0.05 - Double(duration)) }
}

extension Color {
    private func luminance(in environment: EnvironmentValues) -> Double {
        let color = resolve(in: environment)
        return 0.2126 * Double(color.linearRed) + 0.7152 * Double(color.linearGreen) + 0.0722 * Double(color.linearBlue)
    }

    func contrast(with other: Color, in environment: EnvironmentValues) -> Double {
        let a = luminance(in: environment), b = other.luminance(in: environment)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// White or ink, whichever reads better on this color.
    func label(in environment: EnvironmentValues) -> Color {
        let ink = Color(hex: "33190B") ?? .black
        return contrast(with: .white, in: environment) >= contrast(with: ink, in: environment) ? .white : ink
    }
}

#if os(macOS)
private extension View {
    func onScrollWheelNotch(_ perform: @escaping (Int) -> Void) -> some View { modifier(ScrollWheelNotches(perform: perform)) }
}

private struct ScrollWheelNotches: ViewModifier {
    let perform: (Int) -> Void
    @State private var isHovering = false
    @State private var travel: CGFloat = 0
    @State private var monitor: Any?
    private static let notch: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .onHover { isHovering = $0 }
            .onAppear {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                    guard isHovering else { return event }
                    travel += event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * Self.notch
                    let notches = Int(travel / Self.notch)
                    if notches != 0, event.momentumPhase.isEmpty {
                        travel -= CGFloat(notches) * Self.notch
                        perform(notches > 0 ? 1 : -1)
                    }
                    return nil
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}
#endif
