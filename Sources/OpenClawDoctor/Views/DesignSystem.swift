import SwiftUI

// MARK: - Design System (shared across all views)

enum DS {
    // Surface colors
    static let surface     = Color(red: 0.10, green: 0.11, blue: 0.14)
    static let surfaceHigh = Color(red: 0.14, green: 0.15, blue: 0.19)
    static let border      = Color.white.opacity(0.07)

    // Text
    static let textPrimary = Color.white
    static let textMuted   = Color.white.opacity(0.45)

    // State colors
    static let healthy    = Color(red: 0.20, green: 0.90, blue: 0.60)
    static let degraded   = Color(red: 1.00, green: 0.78, blue: 0.20)
    static let recovering = Color(red: 1.00, green: 0.55, blue: 0.15)
    static let down       = Color(red: 1.00, green: 0.30, blue: 0.35)
    static let unknown    = Color.white.opacity(0.35)

    static func stateColor(_ state: ServiceState) -> Color {
        switch state {
        case .healthy:    return healthy
        case .degraded:   return degraded
        case .recovering: return recovering
        case .down:       return down
        case .unknown:    return unknown
        }
    }
}
