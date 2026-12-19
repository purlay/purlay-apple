import Foundation
import PurlayKit
import Testing

@testable import PurlayMacUI

@MainActor
@Suite("the sidebar fold the split view and this window decide between them")
struct SidebarFoldTests {
    private func fold(window: Double, inspector: Bool = true) -> WindowLayout.Fold {
        let widths = WindowLayout.Widths(window: window, sidebar: 280, inspector: 380)
        return WindowLayout.Fold(widths: widths, inspector: inspector)
    }

    @Test("a sidebar the split view folded itself as the window narrowed comes back when the window widens again")
    func splitViewFoldComesBack() {
        var decision = WindowLayout.SidebarFold()
        // The split view hides the sidebar while the window is too narrow, before this window could.
        decision.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 948), resizing: true)
        #expect(decision.foldedForRoom)
        #expect(decision.roomChanged(fold(window: 948), visibility: .detailOnly) == nil)
        #expect(decision.roomChanged(fold(window: 1_180), visibility: .detailOnly) == .all)
        #expect(!decision.foldedForRoom)
        // Seen only after the resize ended, the narrow window still says it was for room.
        var late = WindowLayout.SidebarFold()
        late.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 948), resizing: false)
        #expect(late.roomChanged(fold(window: 1_180), visibility: .detailOnly) == .all)
    }

    @Test("a sidebar the split view folded where this window saw room waits for a wider window, not the next resize")
    func splitViewFoldWaitsForRoom() {
        var decision = WindowLayout.SidebarFold()
        decision.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 1_060), resizing: true)
        #expect(decision.foldedForRoom)
        #expect(decision.roomChanged(fold(window: 1_050), visibility: .detailOnly) == nil)
        #expect(decision.roomChanged(fold(window: 1_060), visibility: .detailOnly) == nil)
        #expect(decision.roomChanged(fold(window: 1_120), visibility: .detailOnly) == .all)
    }

    @Test("a sidebar the person hid stays hidden through a narrower and a wider window")
    func personHiddenStaysHidden() {
        var decision = WindowLayout.SidebarFold()
        decision.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 1_180), resizing: false)
        #expect(!decision.foldedForRoom)
        #expect(decision.roomChanged(fold(window: 948), visibility: .detailOnly) == nil)
        // Still hidden as the window narrows and widens: no change of columns, nothing marked.
        decision.columnsChanged(from: .detailOnly, to: .detailOnly, fold: fold(window: 948), resizing: true)
        #expect(decision.roomChanged(fold(window: 1_180), visibility: .detailOnly) == nil)
        #expect(decision.roomChanged(fold(window: 1_400, inspector: false), visibility: .detailOnly) == nil)
    }

    @Test("this window folds the sidebar for an inspector and brings it back; shown again by hand, nothing waits")
    func windowFoldAndManualShow() {
        var decision = WindowLayout.SidebarFold()
        #expect(decision.roomChanged(fold(window: 948), visibility: .all) == .detailOnly)
        decision.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 948), resizing: false)
        #expect(decision.roomChanged(fold(window: 948, inspector: false), visibility: .detailOnly) == .all)
        #expect(decision.roomChanged(fold(window: 948), visibility: .all) == .detailOnly)
        decision.columnsChanged(from: .detailOnly, to: .all, fold: fold(window: 948), resizing: false)
        #expect(!decision.foldedForRoom)
        #expect(decision.roomChanged(fold(window: 1_180), visibility: .all) == nil)
    }
}
