import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

@MainActor
@Suite("Done lately: Done lately")
struct DoneLatelyWindowTests {
    @Test("an item finished months ago that comes into the cache does not join Done lately (last seven days)")
    func oldFinishedItemStaysOut() async throws {
        let now = "2026-12-10T12:00:00.000Z"
        let old = FakeServer.decoded(
            WorkItem.self,
            """
            {"id":"\(idAt(42_901).value)","projectId":null,\
            "typeId":null,"statusId":null,"parentId":null,"number":1,"title":"Old","body":"",\
            "bodyFormat":"markdown","state":"done","priority":"none","assigneeId":null,\
            "startsOn":null,"dueOn":null,"estimateMinutes":null,"remainingMinutes":null,"rank":"a1","depth":0,\
            "commentCount":0,"completedAt":"2026-01-05T09:00:00.000Z",\
            "createdBy":"\(FakeServer.userID)","updatedBy":"\(FakeServer.userID)","createdAt":"\(now)",\
            "updatedAt":"\(now)"}
            """)
        let h = ModelHarness()
        h.server.edit { $0.workItems = [old] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        #expect(h.model.doneLatelyStatus == .loaded)
        #expect(!h.model.doneLatelyItems.contains { $0.id == old.id })
        // Taking the old finished item on (assigning it to me) is not finishing it this week.
        _ = await h.model.updateWorkItem(old, assigneeID: .some(try #require(h.model.me?.user.id)))
        #expect(!h.model.doneLatelyItems.contains { $0.id == old.id })
    }
}
