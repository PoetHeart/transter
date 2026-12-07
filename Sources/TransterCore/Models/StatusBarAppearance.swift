import CoreGraphics

package enum StatusBarAppearance {
    package static func iconAlpha(hover: Bool, region: Bool, subtitles: Bool) -> CGFloat {
        hover || region || subtitles ? 1 : 0.45
    }
}
