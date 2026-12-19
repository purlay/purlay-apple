import Testing

@testable import PurlayDesign

@Suite("a message as a few lines in a list")
struct MessagePreviewTests {
    @Test("a checklist reads as its words, without dashes, boxes or empty lines")
    func checklist() {
        let content = "## Release checklist\n\n- [x] Bump the version\n- [ ] Tag the build\n* Ship it"
        #expect(MessagePreview.flattened(content) == "Release checklist Bump the version Tag the build Ship it")
    }

    @Test("a quote and a plain sentence keep their words")
    func quoteAndPlain() {
        #expect(MessagePreview.flattened("> Üretim planı hazır\nTeşekkürler") == "Üretim planı hazır Teşekkürler")
        #expect(MessagePreview.flattened("A plain message") == "A plain message")
    }

    @Test("what only looks like a mark is left as written")
    func leavesLookalikes() {
        #expect(MessagePreview.flattened("#general is busy") == "#general is busy")
        #expect(MessagePreview.flattened("-5 degrees") == "-5 degrees")
        #expect(MessagePreview.flattened("").isEmpty)
    }

    @Test("a fenced code block is its code as one inline run, without fences or the language")
    func fencedCode() {
        let content = "Try this:\n```swift\nlet x = 1\nprint(x)\n```\nThanks"
        #expect(MessagePreview.flattened(content) == "Try this: `let x = 1 print(x)` Thanks")
        #expect(MessagePreview.flattened("```\nunclosed") == "`unclosed`")
        #expect(MessagePreview.flattened("```\n```").isEmpty)
        #expect(MessagePreview.flattened("Run ```make test``` first") == "Run ```make test``` first")
        #expect(MessagePreview.flattened("```let x = 1```") == "```let x = 1```")
    }
}
