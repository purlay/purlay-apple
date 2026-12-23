// Written by scripts/icon from Design/purlay.svg and Design/purlay-dark.svg, and refused by scripts/enforcement when it is
// not what the logo says.
// Change the logo and run scripts/icon; never edit this file.
import SwiftUI

/// The logo as `Design/purlay.svg` draws it, in the SVG's own coordinates: its colours, by gradient, and its shapes. Each
/// colour follows the appearance: the dark one is `Design/purlay-dark.svg`'s.
public enum Logo {
    public static let stemStart = Color(light: 0x0750DC, dark: 0x0B72EC)
    public static let stemEnd = Color(light: 0x0A78EE, dark: 0x0F96F2)
    public static let foldStart = Color(light: 0x0A4FC4, dark: 0x1F7DEE)
    public static let foldEnd = Color(light: 0x09358F, dark: 0x1973E9)
    public static let ribbonStart = Color(light: 0x0A7EE0, dark: 0x4BA6EC)
    public static let ribbonMiddle = Color(light: 0x1D93EC, dark: 0x6BB7F2)
    public static let ribbonEnd = Color(light: 0x47ABF3, dark: 0x90CAF7)
    public static let tipStart = Color(light: 0x47ABF3, dark: 0x90CAF7)
    public static let tipEnd = Color(light: 0x7CC4F8, dark: 0xBFE1FB)

    /// The side of the square the logo is drawn in.
    static let canvas: CGFloat = 1024

    /// The shapes, back to front, each filled with its gradient.
    static let shapes: [LogoShape] = [
        LogoShape(
            stops: [
                Gradient.Stop(color: stemStart, location: 0),
                Gradient.Stop(color: stemEnd, location: 1),
            ],
            start: CGPoint(x: 320, y: 610),
            end: CGPoint(x: 320, y: 832),
            steps: [
                .move(248, 690),
                .line(392, 560),
                .line(392, 760),
                .curve(392, 799.76, 359.76, 832, 320, 832),
                .curve(280.24, 832, 248, 799.76, 248, 760),
                .close,
            ]
        ),
        LogoShape(
            stops: [
                Gradient.Stop(color: foldStart, location: 0),
                Gradient.Stop(color: foldEnd, location: 1),
            ],
            start: CGPoint(x: 248, y: 0),
            end: CGPoint(x: 510, y: 0),
            steps: [
                .move(248, 588),
                .curve(248, 528.35, 296.35, 480, 356, 480),
                .line(510, 480),
                .line(510, 540),
                .line(392, 560),
                .line(248, 690),
                .close,
            ]
        ),
        LogoShape(
            stops: [
                Gradient.Stop(color: ribbonStart, location: 0),
                Gradient.Stop(color: ribbonMiddle, location: 0.35),
                Gradient.Stop(color: ribbonEnd, location: 0.76),
            ],
            start: CGPoint(x: 330, y: 744),
            end: CGPoint(x: 470, y: 192),
            steps: [
                .move(520, 192),
                .line(560, 192),
                .curve(679.29, 192, 776, 288.71, 776, 408),
                .curve(776, 527.29, 679.29, 624, 560, 624),
                .line(436, 624),
                .curve(356, 624, 288, 672, 248, 744),
                .line(248, 636),
                .curve(300, 543, 396, 480, 510, 480),
                .line(560, 480),
                .curve(599.76, 480, 632, 447.76, 632, 408),
                .curve(632, 368.24, 599.76, 336, 560, 336),
                .line(520, 336),
                .close,
            ]
        ),
        LogoShape(
            stops: [
                Gradient.Stop(color: tipStart, location: 0),
                Gradient.Stop(color: tipEnd, location: 1),
            ],
            start: CGPoint(x: 560, y: 0),
            end: CGPoint(x: 248, y: 0),
            steps: [
                .move(320, 192),
                .line(560, 192),
                .line(560, 336),
                .line(320, 336),
                .curve(280.24, 336, 248, 303.76, 248, 264),
                .curve(248, 224.24, 280.24, 192, 320, 192),
                .close,
            ]
        ),
    ]
}
