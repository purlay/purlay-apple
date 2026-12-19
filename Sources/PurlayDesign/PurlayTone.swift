import PurlayTokens
import SwiftUI

/// Eight-tone semantic palette (teal and pink since server 0.10.3, D-396) shared by Projects board columns, status pills and health indicators (`tokens.json` v6).
public enum PurlayTone: String, CaseIterable, Sendable {
    case neutral
    case blue
    case violet
    case teal
    case green
    case amber
    case red
    case pink

    public var ink: Color { Color(inkToken) }
    public var background: Color { Color(backgroundToken) }
    public var dot: Color { Color(dotToken) }
    public var edge: Color { Color(edgeToken) }
    public var boardTint: Color { Color(boardTintToken) }

    private var inkToken: TokenColor {
        switch self {
        case .neutral: Colors.pillNeutralInk
        case .blue: Colors.pillBlueInk
        case .violet: Colors.pillVioletInk
        case .teal: Colors.pillTealInk
        case .green: Colors.pillGreenInk
        case .amber: Colors.pillAmberInk
        case .red: Colors.pillRedInk
        case .pink: Colors.pillPinkInk
        }
    }

    private var backgroundToken: TokenColor {
        switch self {
        case .neutral: Colors.pillNeutralBg
        case .blue: Colors.pillBlueBg
        case .violet: Colors.pillVioletBg
        case .teal: Colors.pillTealBg
        case .green: Colors.pillGreenBg
        case .amber: Colors.pillAmberBg
        case .red: Colors.pillRedBg
        case .pink: Colors.pillPinkBg
        }
    }

    private var dotToken: TokenColor {
        switch self {
        case .neutral: Colors.pillNeutralDot
        case .blue: Colors.pillBlueDot
        case .violet: Colors.pillVioletDot
        case .teal: Colors.pillTealDot
        case .green: Colors.pillGreenDot
        case .amber: Colors.pillAmberDot
        case .red: Colors.pillRedDot
        case .pink: Colors.pillPinkDot
        }
    }

    private var edgeToken: TokenColor {
        switch self {
        case .neutral: Colors.pillNeutralEdge
        case .blue: Colors.pillBlueEdge
        case .violet: Colors.pillVioletEdge
        case .teal: Colors.pillTealEdge
        case .green: Colors.pillGreenEdge
        case .amber: Colors.pillAmberEdge
        case .red: Colors.pillRedEdge
        case .pink: Colors.pillPinkEdge
        }
    }

    private var boardTintToken: TokenColor {
        switch self {
        case .neutral: Colors.boardTintNeutral
        case .blue: Colors.boardTintBlue
        case .violet: Colors.boardTintViolet
        case .teal: Colors.boardTintTeal
        case .green: Colors.boardTintGreen
        case .amber: Colors.boardTintAmber
        case .red: Colors.boardTintRed
        case .pink: Colors.boardTintPink
        }
    }
}
