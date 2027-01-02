import RecipeKit
import SwiftUI
import WebKit
#if os(iOS)
import AVFoundation
#endif

@MainActor
final class VideoPlayerController: ObservableObject {
    @Published private(set) var isShown = false
    @Published private(set) var errorMessage: String?
    @Published fileprivate(set) var isPlaying = false
    @Published fileprivate(set) var canPictureInPicture = false
    @Published fileprivate(set) var isPictureInPicture = false
    private(set) var startSeconds = 0
    /// Kept while the page lays itself out differently, as when the phone turns, so the video plays on.
    fileprivate var webView: WKWebView?
    fileprivate var isReady = false
    fileprivate var videoFrame: WKFrameInfo?
    fileprivate var video: RecipeVideo?

    func play(from seconds: Int = 0) {
        startSeconds = seconds
        errorMessage = nil
        #if os(iOS)
        // Picture in Picture keeps playing in the background only under the playback category.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        #endif
        if isShown, isReady {
            seek(to: seconds)
        }
        isShown = true
    }

    /// Where a shown video is, in whole seconds.
    func currentSeconds() async -> Int? {
        guard isShown, let webView else { return nil }
        let value: Any?
        if case .facebook = video {
            guard let videoFrame else { return nil }
            value = try? await webView.evaluateJavaScript("document.querySelector('video').currentTime", in: videoFrame, contentWorld: .page)
        } else {
            value = try? await webView.evaluateJavaScript("player && player.getCurrentTime ? player.getCurrentTime() : 0")
        }
        return (value as? NSNumber).map { Int($0.doubleValue) }
    }

    func pause() {
        if case .facebook = video {
            runInVideoFrame("document.querySelector('video').pause()")
        } else {
            webView?.evaluateJavaScript("if (player && player.pauseVideo) { player.pauseVideo(); }")
        }
    }

    func resume() {
        if case .facebook = video {
            runInVideoFrame("document.querySelector('video').play(); 0")
        } else {
            webView?.evaluateJavaScript("if (player && player.playVideo) { player.playVideo(); }")
        }
    }

    /// Puts the poster back.
    func close() {
        pause()
        isShown = false
        isPlaying = false
        isReady = false
        canPictureInPicture = false
        videoFrame = nil
        webView = nil
    }

    fileprivate func seek(to seconds: Int) {
        if case .facebook = video {
            runInVideoFrame("var v = document.querySelector('video'); v.muted = false; v.currentTime = \(seconds); v.play(); 0")
        } else {
            webView?.evaluateJavaScript("seekTo(\(seconds))")
        }
    }

    private func runInVideoFrame(_ script: String) {
        guard let webView, let videoFrame else { return }
        webView.evaluateJavaScript(script, in: videoFrame, in: .page)
    }

    func togglePictureInPicture() {
        let mode = isPictureInPicture ? "inline" : "picture-in-picture"
        runInVideoFrame("document.querySelector('video').webkitSetPresentationMode('\(mode)')")
    }

    fileprivate func fail(_ message: String) { errorMessage = message }
}

struct VideoPlayerWebView: PlatformViewRepresentable {
    let video: RecipeVideo
    @ObservedObject var controller: VideoPlayerController

    func makeCoordinator() -> Coordinator { Coordinator(controller) }

    private func makeContainer(_ context: Context) -> PlatformView {
        let container = PlatformView()
        let webView = makeWebView(context)
        webView.frame = container.bounds
        #if os(iOS)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        #else
        webView.autoresizingMask = [.width, .height]
        #endif
        container.addSubview(webView)
        return container
    }

    private func makeWebView(_ context: Context) -> WKWebView {
        if let webView = controller.webView, controller.video == video { return webView }
        let configuration = WKWebViewConfiguration()
        #if os(iOS)
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        #endif
        configuration.userContentController.add(context.coordinator, name: "player")
        configuration.userContentController.addUserScript(WKUserScript(source: Self.videoFrameScript, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        let webView = WKWebView(frame: .zero, configuration: configuration)
        #if os(iOS)
        webView.scrollView.isScrollEnabled = false
        webView.isOpaque = false
        #endif
        controller.webView = webView
        controller.video = video
        controller.isReady = false
        let html = switch video {
        case .youTube(let id): Self.html(videoID: id, start: controller.startSeconds)
        case .facebook(let id): Self.facebookHTML(videoID: id)
        }
        // Phones get an embed with no video element to control until it's tapped.
        if case .facebook = video { webView.customUserAgent = FacebookImporter.desktop }
        webView.loadHTMLString(html, baseURL: URL(string: Self.origin))
        return webView
    }

    #if os(iOS)
    func makeUIView(context: Context) -> UIView { makeContainer(context) }
    func updateUIView(_ view: UIView, context: Context) {}
    #else
    func makeNSView(context: Context) -> NSView { makeContainer(context) }
    func updateNSView(_ view: NSView, context: Context) {}
    #endif

    // YouTube rejects embeds that don't identify the host app (errors 152/153), so use the bundle ID as the origin.
    static let origin = "https://" + (Bundle.main.bundleIdentifier ?? "localhost").lowercased()

    static func html(videoID: String, start: Int) -> String {
        """
        <html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000}#p{position:absolute;inset:0;width:100%;height:100%}</style></head>
        <body><div id="p"></div>
        <script src="https://www.youtube.com/iframe_api"></script>
        <script>
        var player;
        function onYouTubeIframeAPIReady() {
          player = new YT.Player('p', {
            videoId: '\(videoID)', width: '100%', height: '100%',
            playerVars: { playsinline: 1, autoplay: 1, start: \(start), rel: 0, origin: '\(origin)', widget_referrer: '\(origin)' },
            events: {
              onReady: function() { window.webkit.messageHandlers.player.postMessage('ready'); },
              onStateChange: function(e) { window.webkit.messageHandlers.player.postMessage('state:' + e.data); },
              onError: function(e) { window.webkit.messageHandlers.player.postMessage('error:' + e.data); }
            }
          });
        }
        function seekTo(s) { if (player && player.seekTo) { player.seekTo(s, true); player.playVideo(); } }
        </script></body></html>
        """
    }

    static func facebookHTML(videoID: String) -> String {
        """
        <html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}iframe{position:absolute;inset:0;width:100%;height:100%;border:0}</style></head>
        <body><iframe id="p" allow="autoplay; encrypted-media; picture-in-picture" allowfullscreen></iframe>
        <script>
        document.getElementById('p').src = '\(FacebookImporter.embedURL(id: videoID).absoluteString)&width=' + Math.round(window.innerWidth);
        </script></body></html>
        """
    }

    /// The video lives in the site's cross-origin frame, so this runs inside it to report the frame and its presentation mode.
    static let videoFrameScript = """
    (function () {
      if (window === window.top || !/(^|\\.)(youtube(-nocookie)?|facebook)\\.com$/.test(location.hostname)) return;
      function attach(video) {
        if (/facebook\\.com$/.test(location.hostname)) {
          video.setAttribute('playsinline', '');
          var ready = function () { window.webkit.messageHandlers.player.postMessage('frame:ready'); };
          if (video.readyState > 0) { ready(); } else { video.addEventListener('loadedmetadata', ready, { once: true }); }
          video.addEventListener('playing', function () { window.webkit.messageHandlers.player.postMessage('state:1'); });
          video.addEventListener('pause', function () { window.webkit.messageHandlers.player.postMessage('state:2'); });
        }
        if (!video.webkitSupportsPresentationMode || !video.webkitSupportsPresentationMode('picture-in-picture')) return;
        window.webkit.messageHandlers.player.postMessage('pip:ready');
        video.addEventListener('webkitpresentationmodechanged', function () {
          window.webkit.messageHandlers.player.postMessage('pip:' + video.webkitPresentationMode);
        });
      }
      var video = document.querySelector('video');
      if (video) { attach(video); return; }
      var observer = new MutationObserver(function () {
        var found = document.querySelector('video');
        if (found) { observer.disconnect(); attach(found); }
      });
      observer.observe(document.documentElement, { childList: true, subtree: true });
    })();
    """

    final class Coordinator: NSObject, WKScriptMessageHandler {
        weak var controller: VideoPlayerController?
        init(_ controller: VideoPlayerController) { self.controller = controller }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? String else { return }
            let frame = message.frameInfo
            Task { @MainActor in
                guard let controller else { return }
                if body == "ready" {
                    controller.isReady = true
                } else if body == "frame:ready" {
                    controller.videoFrame = frame
                    controller.isReady = true
                    controller.seek(to: controller.startSeconds)
                } else if body == "pip:ready" {
                    controller.videoFrame = frame
                    controller.canPictureInPicture = true
                } else if body.hasPrefix("pip:") {
                    controller.isPictureInPicture = body == "pip:picture-in-picture"
                } else if body.hasPrefix("state:") {
                    // 1 = playing, 3 = buffering
                    controller.isPlaying = ["1", "3"].contains(body.dropFirst("state:".count))
                } else if body.hasPrefix("error:") {
                    let code = String(body.dropFirst("error:".count))
                    controller.fail("This video can't be played inside the app (error \(code)). Use Open in YouTube.")
                }
            }
        }
    }
}

#if os(iOS)
typealias PlatformViewRepresentable = UIViewRepresentable
typealias PlatformView = UIView
#else
typealias PlatformViewRepresentable = NSViewRepresentable
typealias PlatformView = NSView
#endif

struct VideoEmbed: View {
    @EnvironmentObject private var library: RecipeLibrary
    let recipe: Recipe
    let video: RecipeVideo
    @ObservedObject var controller: VideoPlayerController
    /// Where the video starts when the poster is tapped.
    var startAt = 0
    /// How far the page has scrolled past its resting position; the video shrinks and pins to the top, playing or not.
    var scrolled: CGFloat = 0
    /// The height of the scroll view the page sits in, so the pinned video can dock at the bottom.
    var viewportHeight: CGFloat = 0
    /// A small player without the "Open in" row.
    var isCompact = false
    /// Square corners, for a player that runs to the screen edges.
    var isEdgeToEdge = false
    /// How far the page runs on past the video's trailing edge, so a trailing corner is the page's rather than the video's.
    var trailingReach: CGFloat = 0
    var showsOpenLink = true
    /// For a player the page doesn't scroll: swiping it down pops it out into a corner.
    var popOut: PopOut?
    /// Brings the page back to where the video sits at full size.
    var onExpand: () -> Void = {}
    @State private var width: CGFloat = 0
    @State private var aspect: Double = 16 / 9
    @AppStorage("videoMiniCorner") private var savedCorner = MiniCorner.topTrailing
    /// Kept apart from the saved one, which can change without the animation around it.
    @State private var movedCorner: MiniCorner?
    @AppStorage("videoMiniZoom") private var zoom = 1.0
    @State private var drag = CGSize.zero
    @GestureState private var pinch = 1.0
    /// Closed in its corner, the poster stays in the page until the video plays again.
    @State private var isClosed = false

    struct PopOut {
        @Binding var isPopped: Bool
        /// Where the popped video's top can go and its bottom can reach, from the held player's top.
        let top: CGFloat
        let bottom: CGFloat
    }

    private static let maxHeight: CGFloat = 560
    /// A long, soft arrival that carries on at the speed of the swipe.
    private static let glide = Animation.spring(duration: 0.55, bounce: 0.14)
    private static let compactMaxHeight: CGFloat = 150
    private static let pinMargin: CGFloat = 8
    private static let shrinkDistance: CGFloat = 160
    private static let pageInset: CGFloat = 24

    private var corner: MiniCorner { movedCorner ?? savedCorner }

    private func move(to new: MiniCorner) {
        movedCorner = new
        savedCorner = new
    }

    private func follow(_ finger: CGSize) {
        withTransaction(\.tracksVelocity, true) { drag = finger }
    }

    private var miniScale: CGFloat {
        guard width > 0 else { return 1 }
        let base: CGFloat = width < 500 ? 168 : 280
        return min(1, 0.92, max(132, base * zoom * pinch) / width)
    }

    private var miniHeight: CGFloat { min(width / aspect, Self.maxHeight) * miniScale }

    private func dockOffset(_ progress: CGFloat) -> CGFloat {
        if let popOut { return (corner.isBottom ? popOut.bottom - miniHeight : popOut.top) * progress }
        guard !isClosed else { return 0 }
        return max(0, scrolled - Self.pinMargin + (corner.isBottom ? (bottomDock + Self.pinMargin) * progress : 0))
    }

    private var sideOffset: CGFloat {
        let margin: CGFloat = isEdgeToEdge ? 12 : 0
        return corner.isLeading ? margin : trailingReach - margin
    }

    /// How far the pinned video sits below the top edge once it has docked at the bottom of the screen.
    private var bottomDock: CGFloat {
        guard viewportHeight > 0, width > 0 else { return 0 }
        return viewportHeight - miniHeight - 2 * Self.pinMargin - Self.pageInset
    }

    var body: some View {
        let progress: CGFloat = if let popOut { popOut.isPopped ? 1 : 0 } else { isClosed ? 0 : min(1, max(0, scrolled / Self.shrinkDistance)) }
        let isMini = progress >= 1 && !isCompact
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if controller.isShown {
                    VideoPlayerWebView(video: video, controller: controller)
                } else {
                    poster
                }
            }
            .aspectRatio(aspect, contentMode: .fit)
            .frame(maxHeight: isCompact ? Self.compactMaxHeight : Self.maxHeight)
            .background(.black)
            .clipShape(RoundedRectangle(cornerRadius: isCompact ? 12 : (isEdgeToEdge ? 0 : 16) * (1 - progress) + 12 / miniScale * progress, style: .continuous))
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .task(id: video) { aspect = await Self.ratio(for: video) }
            .overlay { if isMini { miniControls } }
            .overlay {
                if isMini { RoundedRectangle(cornerRadius: 12 / miniScale, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1 / miniScale).allowsHitTesting(false) }
            }
            #if os(iOS)
            .gesture(VideoPan(isEnabled: isMini || (popOut != nil && controller.isShown), onlyDown: !isMini) { follow($0) } ended: { panEnded($0, isMini: isMini) })
            #endif
            .overlay(alignment: .topLeading) {
                if !isMini, controller.canPictureInPicture, !controller.isPictureInPicture { pictureInPictureButton }
            }
            .scaleEffect(1 - (1 - miniScale) * progress, anchor: corner.isLeading ? .topLeading : .topTrailing)
            .offset(x: sideOffset * progress, y: dockOffset(progress))
            .offset(drag)
            .shadow(color: .black.opacity(isCompact ? 0.25 : 0.3 * progress), radius: isCompact ? 8 : 10 * progress, y: 4)
            .onChange(of: controller.isShown) { _, shown in if shown { isClosed = false } }

            if let message = controller.errorMessage {
                WarningLabel(message: message, tint: .orange).appFont(.footnote)
            }
            if !isCompact, showsOpenLink, let url = URL(string: video.link(at: controller.startSeconds)) {
                Link(destination: url) { Label("Open in \(video.siteName)", systemImage: "arrow.up.right.square") }
                    .appFont(.footnote)
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    /// Covers the web view, which would swallow the touches that move, resize and expand the small player.
    private var miniControls: some View {
        Color.black.opacity(0.001)
            .contentShape(Rectangle())
            .onTapGesture(perform: expand)
            .simultaneousGesture(
                MagnifyGesture()
                    .updating($pinch) { value, pinch, _ in pinch = value.magnification }
                    .onEnded { value in zoom = min(2, max(0.75, zoom * value.magnification)) }
            )
            #if os(macOS)
            .gesture(DragGesture(coordinateSpace: .global).onChanged { follow($0.translation) }.onEnded { panEnded($0.predictedEndTranslation, isMini: true) })
            #endif
            .accessibilityElement()
            .accessibilityLabel("Small video player")
            .accessibilityHint("Expands the video")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, expand)
            .accessibilityAction(named: "Move to Next Corner") { withAnimation(Self.glide) { move(to: corner.next) } }
            .accessibilityAction(named: zoom > 1 ? "Make Smaller" : "Make Larger") { withAnimation(.snappy) { zoom = zoom > 1 ? 1 : 1.6 } }
            .accessibilityIdentifier("video.mini")
            .overlay(alignment: .topTrailing) {
                miniButton("Close Video", symbol: "xmark") {
                    withAnimation(.snappy) {
                        isClosed = true
                        popOut?.isPopped = false
                        controller.close()
                    }
                }
                .scaleEffect(1 / miniScale, anchor: .topTrailing)
            }
            .overlay(alignment: .bottomLeading) {
                if controller.isShown {
                    miniButton(controller.isPlaying ? "Pause" : "Play", symbol: controller.isPlaying ? "pause.fill" : "play.fill") {
                        if controller.isPlaying { controller.pause() } else { controller.resume() }
                    }
                    .scaleEffect(1 / miniScale, anchor: .bottomLeading)
                }
            }
    }

    private func miniButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color(white: 0.22).opacity(0.92), in: Circle())
                .overlay { Circle().strokeBorder(.white.opacity(0.25)) }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func expand() {
        if let popOut { withAnimation(.smooth) { popOut.isPopped = false } } else { onExpand() }
    }

    private func panEnded(_ end: CGSize, isMini: Bool) {
        withAnimation(Self.glide) {
            if isMini {
                move(to: corner.moved(by: end))
            } else if end.height > 120 {
                popOut?.isPopped = true
            }
            drag = .zero
        }
    }

    private var pictureInPictureButton: some View {
        Button { controller.togglePictureInPicture() } label: {
            Image(systemName: "pip.enter")
                .font(isCompact ? .footnote : .body)
                .foregroundStyle(.white)
                .padding(isCompact ? 6 : 10)
                .glassEffect(.regular, in: Circle())
        }
        .buttonStyle(.plain)
        .padding(isCompact ? 4 : 8)
        .accessibilityLabel("Picture in Picture")
    }

    @MainActor private static var known: [RecipeVideo: Double] = [:]

    private static func ratio(for video: RecipeVideo) async -> Double {
        if let cached = known[video] { return cached }
        let ratio = await video.aspectRatio()
        known[video] = ratio
        return ratio
    }

    private var posterURL: URL? {
        switch video {
        case .youTube(let id): URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
        case .facebook: recipe.imageURL.flatMap(URL.init(string:))
        }
    }

    private var poster: some View {
        Button { controller.play(from: startAt) } label: {
            ZStack {
                if library.hasImage(recipe.id) {
                    RecipeImageView(recipe: recipe)
                } else {
                    // The thumbnail letterboxes a 16:9 picture in 4:3; filling 16:9 crops the bars away.
                    AsyncImage(url: posterURL) { image in
                        Color.clear
                            .aspectRatio(aspect, contentMode: .fit)
                            .overlay { image.resizable().scaledToFill() }
                            .clipped()
                    } placeholder: {
                        Color.black
                    }
                }
                Image(systemName: "play.circle.fill")
                    .font(.system(size: isCompact ? 32 : 64))
                    .foregroundStyle(.white)
                    .shadow(radius: 8)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play video")
    }
}

/// Where the pinned video docks while the page scrolls.
private enum MiniCorner: String {
    case topLeading, topTrailing, bottomLeading, bottomTrailing

    /// Clockwise.
    var next: MiniCorner {
        switch self {
        case .topLeading: .topTrailing
        case .topTrailing: .bottomTrailing
        case .bottomTrailing: .bottomLeading
        case .bottomLeading: .topLeading
        }
    }

    var isLeading: Bool { self == .topLeading || self == .bottomLeading }
    var isBottom: Bool { self == .bottomLeading || self == .bottomTrailing }

    /// A swipe of more than a short flick sends the video to the side or edge it points at.
    func moved(by swipe: CGSize) -> MiniCorner {
        let leading = swipe.width < -60 ? true : swipe.width > 60 ? false : isLeading
        let bottom = swipe.height > 60 ? true : swipe.height < -60 ? false : isBottom
        switch (leading, bottom) {
        case (true, false): return .topLeading
        case (false, false): return .topTrailing
        case (true, true): return .bottomLeading
        case (false, true): return .bottomTrailing
        }
    }
}

#if os(iOS)
/// Moves the video from anywhere on it, beside the web view's own touches.
private struct VideoPan: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    /// Only a downward pan starts, leaving sideways ones to the player's scrubber.
    let onlyDown: Bool
    let changed: (CGSize) -> Void
    let ended: (CGSize) -> Void

    init(isEnabled: Bool, onlyDown: Bool, changed: @escaping (CGSize) -> Void, ended: @escaping (CGSize) -> Void) {
        self.isEnabled = isEnabled
        self.onlyDown = onlyDown
        self.changed = changed
        self.ended = ended
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        pan.isEnabled = isEnabled
        context.coordinator.onlyDown = onlyDown
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let moved = pan.translation(in: pan.view?.window)
        switch pan.state {
        case .changed: changed(CGSize(width: onlyDown ? 0 : moved.x, height: onlyDown ? max(0, moved.y) : moved.y))
        case .ended:
            let speed = pan.velocity(in: pan.view?.window)
            ended(CGSize(width: moved.x + speed.x * 0.2, height: moved.y + speed.y * 0.2))
        case .cancelled, .failed: ended(.zero)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onlyDown = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard onlyDown, let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return velocity.y > abs(velocity.x)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            !isPagePan(other)
        }

        // The page's scroll and its swipe down to close both wait until this pan has passed on the touch.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            isPagePan(other)
        }

        private func isPagePan(_ other: UIGestureRecognizer) -> Bool {
            guard other is UIPanGestureRecognizer else { return false }
            var view = other.view
            while let current = view {
                if current is WKWebView { return false }
                view = current.superview
            }
            return true
        }
    }
}
#endif
