import Foundation
import UIKit
import Display

// OldGram: the 2к17 design tokens. Colours, fonts, spacing and radii go here as nested types
// (Tokens2k17.Colors, Tokens2k17.Typography, ...); only 2к17 code uses them.
public enum Tokens2k17 {
    /// The bottom tab bar (TabBar2k17): an opaque bar docked to the bottom edge, icons without titles.
    /// Measured from the 2017 screenshots the bar copies (3 px to the point).
    public enum TabBar {
        /// The bar's own height; the bottom safe area is added below it.
        public static let height: CGFloat = 49.0

        /// The shadow above the separator, fading out upwards over this height.
        public static let shadowHeight: CGFloat = 4.0
        /// The shadow's black, from its top (location 0) to the separator (location 1).
        public static let shadowStops: [(location: CGFloat, alpha: CGFloat)] = [
            (0.0, 0.0),
            (0.25, 0.012),
            (0.5, 0.03),
            (0.75, 0.06),
            (1.0, 0.1)
        ]

        /// The square an icon is drawn in (TabBar2k17Icon), centred in its tab horizontally.
        public static let iconSize: CGFloat = 30.0
        /// The icon square's top, from the bar's top edge.
        public static let iconTop: CGFloat = 10.0
        /// The icon's alpha while its tab is pressed.
        public static let highlightedIconAlpha: CGFloat = 0.4

        /// The badge: a circle for one character, a capsule for more.
        public static let badgeHeight: CGFloat = 18.4
        /// The ring in the bar's background colour that cuts the badge out of the icon under it.
        public static let badgeRingWidth: CGFloat = 1.0
        /// The badge circle's centre, from the icon square's centre. Wider badges grow to the right.
        public static let badgeCenterOffset = CGPoint(x: 13.65, y: -5.55)
        /// The space on each side of the text in a capsule badge.
        public static let badgeHorizontalPadding: CGFloat = 5.5
        public static let badgeFont: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .semibold)

        public struct Colors {
            public let background: UIColor
            public let separator: UIColor
            /// Whether the shadow above the separator is drawn.
            public let hasShadow: Bool
            public let icon: UIColor
            public let selectedIcon: UIColor
            public let badge: UIColor
            public let badgeText: UIColor
        }

        /// The Classic (day) theme.
        public static let day = Colors(
            background: UIColor(rgb: 0xf9f9f9),
            separator: UIColor(rgb: 0xcdcdcd),
            hasShadow: true,
            icon: UIColor(rgb: 0xaaadb2),
            selectedIcon: UIColor(rgb: 0x5f88c6),
            badge: UIColor(rgb: 0xd3524d),
            badgeText: UIColor(rgb: 0xffffff)
        )

        /// The Night theme (PresentationTheme.overallDarkAppearance).
        public static let night = Colors(
            background: UIColor(rgb: 0x1c1c1d),
            separator: UIColor(rgb: 0x3d3d40),
            hasShadow: false,
            icon: UIColor(rgb: 0x8e8e93),
            selectedIcon: UIColor(rgb: 0x6fa1e0),
            badge: UIColor(rgb: 0xd3524d),
            badgeText: UIColor(rgb: 0xffffff)
        )
    }
}
