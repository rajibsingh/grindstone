import AppKit
import SwiftUI

/// Codable sRGB color representation for per-activity colors and Pause color preferences.
/// Gray and amber tones are reserved for paused intervals.
struct RGBAColor: Codable, Equatable, Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    static let defaultFocusBlue = RGBAColor(red: 0.0, green: 0.478, blue: 1.0, alpha: 1.0)
    static let defaultPauseAmber = RGBAColor(red: 0.850, green: 0.635, blue: 0.235, alpha: 1.0)

    /// Curated distinct palette for activities (deliberately excludes gray and amber reserved for pauses).
    static let activityPalette: [RGBAColor] = [
        RGBAColor(red: 0.000, green: 0.478, blue: 1.000, alpha: 1.0), // Blue
        RGBAColor(red: 0.055, green: 0.647, blue: 0.643, alpha: 1.0), // Teal
        RGBAColor(red: 0.204, green: 0.780, blue: 0.349, alpha: 1.0), // Green
        RGBAColor(red: 0.345, green: 0.337, blue: 0.839, alpha: 1.0), // Indigo
        RGBAColor(red: 0.686, green: 0.322, blue: 0.871, alpha: 1.0), // Purple
        RGBAColor(red: 0.945, green: 0.255, blue: 0.420, alpha: 1.0), // Rose
        RGBAColor(red: 0.960, green: 0.415, blue: 0.310, alpha: 1.0), // Coral
        RGBAColor(red: 0.196, green: 0.678, blue: 0.902, alpha: 1.0)  // Sky
    ]

    static func nextDistinctAreaColor(existing: [RGBAColor], preferredFirst: RGBAColor = .defaultFocusBlue) -> RGBAColor {
        if existing.isEmpty {
            return preferredFirst
        }
        let used = Set(existing)
        if let unused = activityPalette.first(where: { !used.contains($0) }) {
            return unused
        }
        return activityPalette[existing.count % activityPalette.count]
    }

    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(color: Color) {
        let nsColor = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.systemBlue
        self.red = Double(nsColor.redComponent)
        self.green = Double(nsColor.greenComponent)
        self.blue = Double(nsColor.blueComponent)
        self.alpha = Double(nsColor.alphaComponent)
    }
}
