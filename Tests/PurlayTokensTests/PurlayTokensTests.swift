import Foundation
import Testing

@testable import PurlayTokens

/// The tokens are the server's (`tokens.json`), and the app's vocabulary is exactly theirs: the same names, the same values,
/// and every pair the web holds readable is readable here, in both appearances (§6.6, mirroring `tokens.test.ts`).
@Suite("PurlayTokens")
struct PurlayTokensTests {
    private static let bundle = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Contract/bundle")

    private func file(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.bundle.appendingPathComponent(name))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func names(_ group: String, in tokens: [String: Any]) throws -> [String] {
        let object = try #require(tokens[group] as? [String: Any])
        let list = try #require(object["tokens"] as? [[String: Any]])
        return list.compactMap { $0["name"] as? String }
    }

    /// One site of a named contrast exception: a foreground on a background in one theme.
    struct ContrastSite: Hashable {
        let foreground: String
        let background: String
        let theme: String
    }

    /// The server's named contrast exceptions (D-401), site by site as `packages/tokens/exceptions.json` lists them; the
    /// bundle does not carry them. A pair is excused only at the sites below, in no other background or theme.
    /// `soft-control-edge`: a control's resting edge in the light theme is soft by design (D-247).
    /// `composer-focus-edge`: the focused composer's edge, whose caret is the other focus cue.
    static let namedExceptions: Set<ContrastSite> = {
        let softControlEdge = ["surface-000", "surface-050", "surface-100", "surface-200", "accent-subtle", "code-bg"]
            .map { ContrastSite(foreground: "border-strong", background: $0, theme: "light") }
        let composerFocusEdge = ["surface-000", "surface-050", "surface-100", "surface-200"].flatMap { background in
            ["dark", "light", "midnight"].map {
                ContrastSite(foreground: "composer-focus", background: background, theme: $0)
            }
        }
        return Set(softControlEdge + composerFocusEdge)
    }()

    /// The themes a pair is held in: the one it names, or light and dark.
    private static func themes(of pair: ContrastPair) -> [String] {
        pair.theme.map { [$0] } ?? ["light", "dark"]
    }

    private static func ratio(of pair: ContrastPair, in theme: String) -> Double {
        switch theme {
        case "midnight":
            let back = pair.background.midnight
            return RGBA.contrast(pair.foreground.midnight.over(back), back)
        case "dark": return pair.ratio(in: .dark)
        default: return pair.ratio(in: .light)
        }
    }

    @Test("every pair that must be readable is, in light and in dark", arguments: ContrastPairs.all.indices)
    func contrast(index: Int) {
        let pair = ContrastPairs.all[index]
        // A surface step is taste the server measures and reports, never refuses (D-401).
        guard pair.tier != "surface" else { return }
        for theme in Self.themes(of: pair) {
            let site = ContrastSite(foreground: pair.foreground.name, background: pair.background.name, theme: theme)
            guard !Self.namedExceptions.contains(site) else { continue }
            let ratio = Self.ratio(of: pair, in: theme)
            #expect(
                ratio >= pair.minimum,
                "\(pair.foreground.name) on \(pair.background.name) in \(theme): \(ratio) < \(pair.minimum) (\(pair.why))"
            )
            if let maximum = pair.maximum {
                #expect(
                    ratio <= maximum,
                    "\(pair.foreground.name) on \(pair.background.name) in \(theme): \(ratio) > \(maximum) (\(pair.why))"
                )
            }
        }
    }

    @Test("the app names exactly the colours, steps and styles the file does, in its order")
    func vocabulary() throws {
        let tokens = try file("tokens.json")
        #expect(Colors.all.map(\.name) == (try names("color", in: tokens)))
        #expect(Spacing.names == (try names("spacing", in: tokens)))
        #expect(Radius.names == (try names("radius", in: tokens)))
        #expect(Size.names == (try names("size", in: tokens)))
        #expect(Stroke.names == (try names("borderWidth", in: tokens)))
        #expect(Motion.names == (try names("duration", in: tokens)) + (try names("easing", in: tokens)))
        #expect(Shadows.all.map(\.name) == (try names("shadow", in: tokens)))
        let pairs = try #require(try file("pairs.json")["pairs"] as? [[String: Any]])
        #expect(ContrastPairs.all.count == pairs.count)
    }

    @Test("a value is the file's, to the last bit a byte can say")
    func values() {
        #expect(Colors.surface100.light == RGBA(1, 1, 1, 1))
        #expect(Colors.accent.light == RGBA(0x25 / 255, 0x63 / 255, 0xeb / 255, 1))
        // The focus ring is a lighter blue in the dark themes.
        #expect(Colors.focusRing.dark == RGBA(hex: 0x6f8fe8))
        #expect(Colors.scrim.light.alpha == 0.4)
        #expect(Spacing.space4 == 16)
        #expect(Radius.radiusPill == 9999)
        #expect(Motion.durationCollapse == .milliseconds(100))
        #expect(Typography.body.size == 14 && Typography.body.weight == 400 && Typography.body.family == .sans)
        #expect(Typography.code.family == .mono)
        #expect(Typography.pageTitle.family == .work)
        #expect(Typography.display.tracking == -0.02)
    }

    @Test(
        "contrast is WCAG's: black on white is 21, a colour on itself is 1, and a translucent colour is laid over first"
    )
    func wcag() {
        #expect(abs(RGBA.contrast(RGBA(0, 0, 0, 1), RGBA(1, 1, 1, 1)) - 21) < 0.001)
        #expect(RGBA.contrast(Colors.accent.light, Colors.accent.light) == 1)
        #expect(RGBA(0, 0, 0, 0).over(RGBA(1, 1, 1, 1)) == RGBA(1, 1, 1, 1))
    }
}
