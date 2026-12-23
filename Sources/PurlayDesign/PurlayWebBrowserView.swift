import PurlayTokens
import SwiftUI
import WebKit

/// Reusable in-app web viewer sheet with Back/Forward/Reload controls, load progress bar, and one-click external browser handoff.
public struct PurlayInAppBrowserSheet: View {
    private let initialURL: URL
    private let fallbackTitle: String?
    private let openInBrowserLabel: Text
    private let closeLabel: Text
    private let backLabel: Text
    private let forwardLabel: Text
    private let reloadLabel: Text
    private let onOpenInBrowser: () -> Void
    private let onClose: () -> Void

    @State private var controller = WebController()
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(
        url: URL,
        title: String? = nil,
        openInBrowserLabel: Text,
        closeLabel: Text,
        backLabel: Text = Text("Back"),
        forwardLabel: Text = Text("Forward"),
        reloadLabel: Text = Text("Reload"),
        onOpenInBrowser: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.initialURL = url
        self.fallbackTitle = title
        self.openInBrowserLabel = openInBrowserLabel
        self.closeLabel = closeLabel
        self.backLabel = backLabel
        self.forwardLabel = forwardLabel
        self.reloadLabel = reloadLabel
        self.onOpenInBrowser = onOpenInBrowser
        self.onClose = onClose
    }

    private var headerTitle: String {
        if let title = controller.pageTitle, !title.isEmpty {
            return title
        }
        if let fallbackTitle, !fallbackTitle.isEmpty {
            return fallbackTitle
        }
        return initialURL.host(percentEncoded: false) ?? initialURL.absoluteString
    }

    private var displayHost: String {
        let active = controller.currentURL ?? initialURL
        return active.host(percentEncoded: false) ?? active.absoluteString
    }

    private var usesCompactBar: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var isHTTPS: Bool {
        (controller.currentURL ?? initialURL).scheme?.lowercased() == "https"
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar

            ZStack(alignment: .top) {
                WebViewContainer(initialURL: initialURL, controller: controller)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Brand.surface100)

                if let errorMessage = controller.loadError {
                    VStack(spacing: Spacing.space3) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.largeTitle)
                            .foregroundStyle(Brand.inkMuted)
                            .accessibilityHidden(true)
                        Text(verbatim: errorMessage)
                            .font(.callout)
                            .foregroundStyle(Brand.inkMuted)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 320)
                        HStack(spacing: Spacing.space2) {
                            Button(action: controller.reload) {
                                reloadLabel
                            }
                            .purlayActionButton(.primary, compact: true, shape: .capsule)

                            Button(action: onOpenInBrowser) {
                                openInBrowserLabel
                            }
                            .purlayActionButton(.secondary, compact: true, shape: .capsule)
                        }
                    }
                    .padding(Spacing.space6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Brand.surface100)
                }

                if controller.isLoading {
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(Brand.accent)
                            .frame(width: max(24, proxy.size.width * controller.estimatedProgress), height: 2)
                            .animation(
                                Motion.snappy.animation(reduceMotion: reduceMotion),
                                value: controller.estimatedProgress
                            )
                    }
                    .frame(height: 2)
                    .allowsHitTesting(false)
                }
            }

            if usesCompactBar {
                compactBottomBar
            }
        }
        .background(Brand.surface100)
        #if os(macOS)
        .frame(minWidth: 880, idealWidth: 960, minHeight: 620, idealHeight: 680)
        .onExitCommand(perform: onClose)
        #endif
    }

    private var navigationButtons: some View {
        HStack(spacing: Spacing.space1) {
            Button {
                controller.goBack()
            } label: {
                Image(systemName: "chevron.left")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .disabled(!controller.canGoBack)
            .accessibilityLabel(backLabel)

            Button {
                controller.goForward()
            } label: {
                Image(systemName: "chevron.right")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .disabled(!controller.canGoForward)
            .accessibilityLabel(forwardLabel)

            Button {
                controller.reload()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .accessibilityLabel(reloadLabel)
        }
    }

    private var headerBar: some View {
        HStack(spacing: Spacing.space2) {
            if !usesCompactBar {
                navigationButtons
            }

            HStack(spacing: Spacing.space1_5) {
                Image(systemName: isHTTPS ? "lock.fill" : "globe")
                    .font(.caption2)
                    .foregroundStyle(isHTTPS ? Brand.successText : Brand.warningText)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: headerTitle)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                    Text(verbatim: displayHost)
                        .font(.caption2)
                        .foregroundStyle(Brand.inkMuted)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.space2_5)
            .padding(.vertical, Spacing.space1)
            .background(Brand.field, in: .rect(cornerRadius: Radius.radiusControl))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusControl)
                    .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
                    .allowsHitTesting(false)
            }

            if !usesCompactBar {
                Button(action: onOpenInBrowser) {
                    Label {
                        openInBrowserLabel
                    } icon: {
                        Image(systemName: "safari")
                    }
                }
                .purlayActionButton(.secondary, compact: true, shape: .capsule)
            }

            Button(action: onClose) {
                Label {
                    closeLabel
                } icon: {
                    Image(systemName: "xmark")
                }
            }
            .labelStyle(.iconOnly)
            .purlayActionButton(.ghost, compact: true, shape: .circle)
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2_5)
        .background(Brand.workSurface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Brand.hairline(contrast))
                .frame(height: Stroke.strokeHairline)
        }
    }

    private var compactBottomBar: some View {
        HStack(spacing: Spacing.space2) {
            navigationButtons
            Spacer(minLength: Spacing.space2)
            Button(action: onOpenInBrowser) {
                Label {
                    openInBrowserLabel
                } icon: {
                    Image(systemName: "safari")
                }
            }
            .purlayActionButton(.secondary, compact: true, shape: .capsule)
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .background(Brand.workSurface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Brand.hairline(contrast))
                .frame(height: Stroke.strokeHairline)
        }
    }
}

@MainActor
@Observable
private final class WebController: NSObject, WKNavigationDelegate {
    var canGoBack = false
    var canGoForward = false
    var isLoading = true
    var estimatedProgress = 0.1
    var currentURL: URL?
    var pageTitle: String?
    var loadError: String?

    private weak var webView: WKWebView?
    private var loadedInitialURL: URL?
    private var observations: [NSKeyValueObservation] = []

    func attach(_ view: WKWebView, initialURL: URL) {
        if webView !== view {
            webView = view
            view.navigationDelegate = self
            // The closures may run on any thread, so each reads the new value from the change, never from the view.
            observations = [
                view.observe(\.canGoBack, options: [.initial, .new]) { [weak self] _, change in
                    guard let value = change.newValue else { return }
                    Task { @MainActor in self?.canGoBack = value }
                },
                view.observe(\.canGoForward, options: [.initial, .new]) { [weak self] _, change in
                    guard let value = change.newValue else { return }
                    Task { @MainActor in self?.canGoForward = value }
                },
                view.observe(\.isLoading, options: [.initial, .new]) { [weak self] _, change in
                    guard let value = change.newValue else { return }
                    Task { @MainActor in self?.isLoading = value }
                },
                view.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] _, change in
                    guard let value = change.newValue else { return }
                    Task { @MainActor in self?.estimatedProgress = max(0.08, value) }
                },
                view.observe(\.url, options: [.initial, .new]) { [weak self] _, change in
                    let value = change.newValue ?? nil
                    Task { @MainActor in self?.currentURL = value }
                },
                view.observe(\.title, options: [.initial, .new]) { [weak self] _, change in
                    let value = change.newValue ?? nil
                    Task { @MainActor in self?.pageTitle = value }
                },
            ]
        }

        if loadedInitialURL != initialURL {
            loadedInitialURL = initialURL
            loadError = nil
            view.load(URLRequest(url: initialURL))
        }
    }

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func reload() {
        loadError = nil
        if let webView, webView.url != nil {
            webView.reload()
        } else if let loadedInitialURL {
            webView?.load(URLRequest(url: loadedInitialURL))
        }
    }

    nonisolated func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?) {
        Task { @MainActor in
            self.loadError = nil
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: Error) {
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return }
        let message = error.localizedDescription
        Task { @MainActor in
            self.loadError = message
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation?,
        withError error: Error
    ) {
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return }
        let message = error.localizedDescription
        Task { @MainActor in
            self.loadError = message
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let scheme = navigationAction.request.url?.scheme?.lowercased()
        decisionHandler(scheme == "http" || scheme == "https" ? .allow : .cancel)
    }
}

#if os(macOS)
private struct WebViewContainer: NSViewRepresentable {
    let initialURL: URL
    let controller: WebController

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.setValue(false, forKey: "drawsBackground")
        controller.attach(webView, initialURL: initialURL)
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        controller.attach(nsView, initialURL: initialURL)
    }
}
#else
private struct WebViewContainer: UIViewRepresentable {
    let initialURL: URL
    let controller: WebController

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        controller.attach(webView, initialURL: initialURL)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        controller.attach(uiView, initialURL: initialURL)
    }
}
#endif
