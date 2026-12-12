import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

/// What can be started from anywhere in Chat: a message, a channel, a channel to join, and a workspace. On a phone it is
/// the round button in the corner the thumb rests in; beside an iPad's sidebar it is a button in the sidebar's bar.
struct ComposeMenu: View {
    enum Look {
        case floating
        case toolbar
    }

    let scope: ChatScope
    let words: ChatStrings
    let look: Look
    var onOpenChannel: (@MainActor (Uuid) -> Void)?
    var onNewWorkspace: (@MainActor () -> Void)?
    var newProjectTitle: LocalizedStringResource?
    var onCreateProject: (@MainActor () -> Void)?

    @State private var showingNewMessage = false
    @State private var showingNewChannel = false
    @State private var showingBrowseChannels = false

    var body: some View {
        menu
            .sheet(isPresented: $showingNewMessage) {
                NewMessageSheet(scope: scope, words: words) { id in onOpenChannel?(id) }
            }
            .sheet(isPresented: $showingNewChannel) {
                CreateChannelSheet(scope: scope, words: words) { id in onOpenChannel?(id) }
            }
            .sheet(isPresented: $showingBrowseChannels) {
                BrowseChannelsSheet(scope: scope, words: words) { id in onOpenChannel?(id) }
            }
    }

    @ViewBuilder
    private var menu: some View {
        switch look {
        case .floating:
            Menu {
                items
            } label: {
                // The glyph alone, inset from the circle the system draws around it, so nothing of it reaches the edge.
                Image(systemName: "square.and.pencil")
                    .font(.title3.weight(.semibold))
                    .frame(width: Self.glyphSide, height: Self.glyphSide)
            }
            .purlayFloatingAction()
            .purlayPointerHover()
            .accessibilityLabel(Text(words.createNew))
            .accessibilityIdentifier("chat.createMenu")
        case .toolbar:
            Menu {
                items
            } label: {
                Label {
                    Text(words.createNew)
                } icon: {
                    Image(systemName: "square.and.pencil")
                }
                .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
            }
            .purlayPointerHover()
            .accessibilityIdentifier("chat.createMenu")
        }
    }

    @ViewBuilder
    private var items: some View {
        Button {
            showingNewMessage = true
        } label: {
            Label {
                Text(words.newMessage)
            } icon: {
                Image(systemName: "square.and.pencil")
            }
        }
        Button {
            showingNewChannel = true
        } label: {
            Label {
                Text(words.newChannel)
            } icon: {
                Image(systemName: "number")
            }
        }
        Button {
            showingBrowseChannels = true
        } label: {
            Label {
                Text(words.browseChannels)
            } icon: {
                Image(systemName: "rectangle.stack")
            }
        }
        if let newProjectTitle, let onCreateProject {
            Divider()
            Button {
                onCreateProject()
            } label: {
                Label {
                    Text(newProjectTitle)
                } icon: {
                    Image(systemName: "folder.badge.plus")
                }
            }
        }
        if let onNewWorkspace {
            if onCreateProject == nil {
                Divider()
            }
            Button {
                onNewWorkspace()
            } label: {
                Label {
                    Text(words.newWorkspace)
                } icon: {
                    Image(systemName: "plus.circle")
                }
            }
        }
    }

    /// The floating button's circle, and the room its glyph has inside it.
    static let floatingSide: CGFloat = 56
    private static let glyphSide: CGFloat = 40
}
