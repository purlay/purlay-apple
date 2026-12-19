import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayWords
import SwiftUI

extension View {
    /// The item's context menu (D-417) and its delete question: Open, Assign to me, Mark done or Reopen, Copy ID (an
    /// item in no project has none, so `itemKey` is nil), then Delete. On a phone a held row chooses instead, so the
    /// caller passes `isMenuEnabled: false` there.
    func workItemActions(
        model: AppModel,
        item: WorkItem,
        itemKey: String?,
        isMenuEnabled: Bool = true,
        onOpen: @escaping () -> Void
    ) -> some View {
        workItemActions(
            model: model,
            item: item,
            itemKey: itemKey,
            isMenuEnabled: isMenuEnabled,
            onOpen: onOpen,
            extra: { EmptyView() }
        )
    }

    /// The same menu with `extra` first (Move to, Projects, Priority).
    func workItemActions<Extra: View>(
        model: AppModel,
        item: WorkItem,
        itemKey: String?,
        isMenuEnabled: Bool = true,
        onOpen: @escaping () -> Void,
        @ViewBuilder extra: @escaping () -> Extra
    ) -> some View {
        modifier(
            WorkItemActionsModifier(
                model: model,
                item: item,
                itemKey: itemKey,
                isMenuEnabled: isMenuEnabled,
                onOpen: onOpen,
                extra: extra
            )
        )
    }
}

private struct WorkItemActionsModifier<Extra: View>: ViewModifier {
    let model: AppModel
    let item: WorkItem
    let itemKey: String?
    let isMenuEnabled: Bool
    let onOpen: () -> Void
    let extra: () -> Extra

    @State private var isConfirmingDelete = false

    func body(content: Content) -> some View {
        Group {
            if isMenuEnabled {
                content.contextMenu { menuItems }
            } else {
                content
            }
        }
        .confirmationDialog(
            Text(ProjectsWords.deleteItem),
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                Task { await model.deleteWorkItem(item) }
            } label: {
                Text(ProjectsWords.deleteItem)
            }
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: {
            Text(ProjectsWords.deleteNamedItemConfirm(WorkItemCardFormat.deleteName(item, key: itemKey)))
        }
    }

    @ViewBuilder
    private var menuItems: some View {
        extra()

        Button(action: onOpen) {
            Label {
                Text(ProjectsWords.openItem)
            } icon: {
                Image(systemName: "arrow.up.forward.square")
            }
        }

        if let me = model.me?.user.id, item.assigneeId != me {
            Button {
                Task { await model.updateWorkItem(item, assigneeID: .some(me)) }
            } label: {
                Label {
                    Text(ProjectsWords.assignToMe)
                } icon: {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                }
            }
        }

        Button {
            let nextState: WorkItemState = item.state == .done ? .open : .done
            Task { await model.updateWorkItem(item, state: nextState) }
        } label: {
            Label {
                Text(item.state == .done ? ProjectsWords.reopenItem : ProjectsWords.markComplete)
            } icon: {
                Image(systemName: item.state == .done ? "arrow.uturn.backward.circle" : "checkmark.circle")
            }
        }

        if let itemKey {
            Button {
                PurlayPasteboard.copy(itemKey)
            } label: {
                Label {
                    Text(ProjectsWords.copyItemID)
                } icon: {
                    Image(systemName: "doc.on.doc")
                }
            }
        }

        Divider()

        Button(role: .destructive) {
            isConfirmingDelete = true
        } label: {
            Label {
                Text(ProjectsWords.deleteItem)
            } icon: {
                Image(systemName: "trash")
            }
        }
    }
}
