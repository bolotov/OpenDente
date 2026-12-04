import SwiftUI

/// Standardized design tokens for OpenDente's custom compact view hierarchy.
/// Maps typography, icon sizing, paddings, and component dimensions to macOS compact standards.
enum AppStyle {

    // MARK: - Typography

    enum Typography {
        /// Header title text (13pt, semibold)
        static let headerTitle = Font.system(size: 13, weight: .semibold)

        /// Compact subheader & section text (11pt, regular)
        static let subheader = Font.system(size: 11)

        /// Compact subheader & status text (11pt, medium)
        static let subheaderMedium = Font.system(size: 11, weight: .medium)

        /// Compact body text (11pt, regular)
        static let bodyCompact = Font.system(size: 11)

        /// Compact detail row value (11pt, medium, monospaced)
        static let detailValue = Font.system(size: 11, weight: .medium, design: .monospaced)

        /// Caption text for warnings and mini buttons (10pt, regular)
        static let caption = Font.system(size: 10)

        /// Caption text for status & warnings (10pt, medium)
        static let captionMedium = Font.system(size: 10, weight: .medium)

        /// Caption icon / bold text (10pt, bold)
        static let captionBold = Font.system(size: 10, weight: .bold)

        /// Caption monospaced text (10pt, medium, monospaced)
        static let captionMonospaced = Font.system(size: 10, weight: .medium, design: .monospaced)

        /// Micro label for adapter details (9pt, medium, monospaced)
        static let microMonospaced = Font.system(size: 9, weight: .medium, design: .monospaced)

        /// Battery bar percentage label (12pt, semibold, monospaced)
        static let batteryPercentage = Font.system(size: 12, weight: .semibold, design: .monospaced)

        /// Large monospaced battery percentage label (14pt, semibold, monospaced)
        static let batteryPercentageLarge = Font.system(size: 14, weight: .semibold, design: .monospaced)
    }

    // MARK: - Icon Size

    enum IconSize {
        /// Header action buttons (14pt)
        static let headerAction: CGFloat = 14

        /// Standard compact icons (11pt)
        static let standard: CGFloat = 11

        /// Compact status / warning icons (10pt)
        static let compact: CGFloat = 10

        /// Micro flow arrow icons (8pt)
        static let micro: CGFloat = 8

        /// Power flow source icon (14pt)
        static let sourceIcon: CGFloat = 14

        /// Power flow bar target icon (11pt)
        static let flowBarIcon: CGFloat = 11
    }

    // MARK: - Padding

    enum Padding {
        /// Standard horizontal padding for popover sections (16pt)
        static let horizontalSection: CGFloat = 16

        /// Top padding for popover header (12pt)
        static let verticalHeaderTop: CGFloat = 12

        /// Bottom padding for popover header (8pt)
        static let verticalHeaderBottom: CGFloat = 8

        /// Vertical padding for battery bar (12pt)
        static let verticalBatteryBar: CGFloat = 12

        /// Vertical padding for warning bars (6pt)
        static let verticalWarning: CGFloat = 6

        /// Vertical padding for details grid (10pt)
        static let verticalDetails: CGFloat = 10

        /// Vertical padding for bottom bar (8pt)
        static let verticalBottomBar: CGFloat = 8

        /// Padding around power flow view card (10pt)
        static let powerFlowCard: CGFloat = 10
    }

    // MARK: - Spacing

    enum Spacing {
        /// Micro spacing (2pt)
        static let tiny: CGFloat = 2

        /// Compact spacing (4pt)
        static let compact: CGFloat = 4

        /// Standard item spacing (6pt)
        static let standard: CGFloat = 6

        /// Medium item spacing (8pt)
        static let medium: CGFloat = 8

        /// Large section spacing (12pt)
        static let large: CGFloat = 12
    }

    // MARK: - Dimensions

    enum Dimensions {
        /// Width of main popover window (320pt)
        static let popoverWidth: CGFloat = 320

        /// Width of settings window (500pt)
        static let settingsWidth: CGFloat = 500

        /// Height of battery status bar (28pt)
        static let batteryBarHeight: CGFloat = 28

        /// Height of power flow bar (20pt)
        static let flowBarHeight: CGFloat = 20

        /// Width of power flow source label column (44pt)
        static let sourceLabelWidth: CGFloat = 44

        /// Width of charge limit indicator line (2pt)
        static let limitIndicatorWidth: CGFloat = 2

        /// Width of sailing lower bound line (1pt)
        static let sailingIndicatorWidth: CGFloat = 1
    }

    // MARK: - Corner Radius

    enum CornerRadius {
        /// Small corner radius for internal bars (3pt)
        static let small: CGFloat = 3

        /// Medium corner radius for battery bar (6pt)
        static let medium: CGFloat = 6

        /// Standard corner radius for power flow card (8pt)
        static let standard: CGFloat = 8
    }
}
