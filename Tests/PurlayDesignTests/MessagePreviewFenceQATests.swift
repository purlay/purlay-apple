import Testing

@testable import PurlayDesign

/// QA pins (qa/ux-open-items): a code fence closes only on a fence of its own mark, at least as long as the one that opened
/// it (CommonMark 4.5). A pasted Markdown sample inside a longer fence, or a backtick fence inside a tilde one, is code.
@Suite("a message preview's code fences, as CommonMark closes them")
struct MessagePreviewFenceQATests {
    @Test("a backtick line inside a tilde fence is code, not the fence's end")
    func tildeFenceHoldsBackticks() {
        // Today: "`a` b" -- the ``` line closes the ~~~ block and "b" leaks out as prose.
        #expect(MessagePreview.flattened("~~~\na\n```\nb\n~~~") == "a ``` b")
    }

    @Test("a shorter fence inside a longer one is code, not the fence's end")
    func longerFenceHoldsShorter() {
        // Today: "let x" -- the inner ```swift closes the outer ```` block.
        #expect(MessagePreview.flattened("````\n```swift\nlet x\n```\n````") == "```swift let x ```")
    }
}
