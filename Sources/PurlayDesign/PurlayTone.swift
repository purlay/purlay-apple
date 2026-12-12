import PurlayTokens
import SwiftUI

/// Six-tone semantic palette shared by Projects board columns, status pills and health indicators (`tokens.json` v6).
public enum PurlayTone: String, CaseIterable, Sendable {
    case neutral
    case blue
    case violet
    case green
    case amber
    case red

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
        case .green: Colors.pillGreenInk
        case .amber: Colors.pillAmberInk
        case .red: Colors.pillRedInk
        }
    }

    private var backgroundToken: TokenColor {
        switch self {
        case .neutral: Colors.pillNeutralBg
        case .blue: Colors.pillBlueBg
        case .violet: Colors.pillVioletBg
        case .green: Colors.pillGreenBg
        case .amber: Colors.pillAmberBg
        case .red: Colors.pillRedBg
        }
    }

    private var dotToken: TokenColor {
        switch self {
        case .neutral: Colors.pillNeutralDot
        case .blue: Colors.pillBlueDot
        case .violet: Colors.pillVioletDot
        case .green: Colors.pillGreenDot
        case .amber: Colors.pillAmberDot
        case .red: Colors.pillRedDot
        }
    }

    private var edgeToken: TokenColor {
        switch self {
        case .neutral: Colors.pillNeutralEdge
        case .blue: Colors.pillBlueEdge
        case .violet: Colors.pillVioletEdge
        case .green: Colors.pillGreenEdge
        case .amber: Colors.pillAmberEdge
        case .red: Colors.pillRedEdge
        }
    }

    private var boardTintToken: TokenColor {
        switch self {
        case .neutral: Colors.boardTintNeutral
        case .blue: Colors.boardTintBlue
        case .violet: Colors.boardTintViolet
        case .green: Colors.boardTintGreen
        case .amber: Colors.boardTintAmber
        case .red: Colors.boardTintRed
        }
    }
}
