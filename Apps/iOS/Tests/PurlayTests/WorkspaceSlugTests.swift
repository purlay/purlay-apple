import Testing

@testable import Purlay

@Suite("the address a new workspace's name gives")
struct WorkspaceSlugTests {
    @Test("Turkish letters keep the letter under the accent")
    func foldsAccents() {
        #expect(CreateWorkspaceSheet.slugify("Çağ Üretim İşleri") == "cag-uretim-isleri")
        #expect(CreateWorkspaceSheet.slugify("Işık Hızı") == "isik-hizi")
    }

    @Test("spaces and signs become one hyphen, and none is left at either end")
    func separates() {
        #expect(CreateWorkspaceSheet.slugify("  Acme   Labs!  ") == "acme-labs")
        #expect(CreateWorkspaceSheet.slugify("R&D / 2026") == "r-d-2026")
    }

    @Test("nothing a name could be gives no address, and a long name is cut without a hyphen at its end")
    func edges() {
        #expect(CreateWorkspaceSheet.slugify("").isEmpty)
        #expect(CreateWorkspaceSheet.slugify("🚀 !!!").isEmpty)
        let long = CreateWorkspaceSheet.slugify(String(repeating: "abcdefghi ", count: 8))
        #expect(long.count <= 40)
        #expect(!long.hasSuffix("-"))
    }
}
