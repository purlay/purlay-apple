import PurlayTokens
import SwiftUI

extension Brand {
    /// A Board column a card is carried over: the 2px ring inside its well (D-418 item 3).
    public static let boardDropRing = Color(Colors.workFocus)
    /// A chosen card's line and tick, the check's blue (D-416).
    public static let checkFill = Color(Colors.checkFill)
    /// A work-in-progress count past a limit that warns: solid amber (D-396, D-400).
    public static let wipWarnFill = Color(Colors.solidAmberBg)
    public static let wipWarnInk = Color(Colors.solidAmberInk)
    /// A work-in-progress count at or past a limit that refuses: solid red (D-396, D-400).
    public static let wipRefuseFill = Color(Colors.solidRedBg)
    public static let wipRefuseInk = Color(Colors.solidRedInk)
}
