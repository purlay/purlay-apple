#if os(iOS)
import SafariServices
import SwiftUI

/// A page from a message, in Safari's own sheet: its address shows, the person's content blockers work, and the app sees nothing of
/// what they do there.
struct SafariPage: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
#endif
