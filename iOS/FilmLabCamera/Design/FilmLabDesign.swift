// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

enum FilmLabDesign {
    enum Palette {
        static let cameraSurface = sRGB(0x141618)
        static let cameraPanel = sRGB(0x202428)
        static let cameraText = sRGB(0xF3F4F4)
        static let cameraSecondary = sRGB(0xB7BABD)
        static let cameraAccent = sRGB(0xE8BF7A)
        static let cameraOutline = cameraText.opacity(0.18)
        static let finderOverlay = cameraPanel.opacity(0.94)
        static let selectedFill = cameraAccent.opacity(0.16)

        static let lightTable = sRGB(0xE4E4E4)
        static let tableControl = sRGB(0xF7F7F7)
        static let tableText = sRGB(0x181A1B)
        static let tableSecondary = sRGB(0x52565A)
        static let tableAccent = sRGB(0x744810)

        static let filmBase = sRGB(0x101010)
        static let rebateInk = sRGB(0xD5A153)
        static let loupeRim = sRGB(0x2B2D2F)

        private static func sRGB(_ hex: UInt32) -> Color {
            Color(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
        }
    }

    enum Typography {
        static let wordmark = Font.system(size: 16, weight: .semibold)
        static let wordmarkTracking: CGFloat = 2.4
        static let label = Font.caption.weight(.medium)
        static let readout = Font.caption.monospacedDigit().weight(.semibold)
        static let dialReadout = Font.subheadline.monospacedDigit().weight(.semibold)
    }

    enum Spacing {
        static let compact: CGFloat = 4
        static let inline: CGFloat = 8
        static let group: CGFloat = 12
        static let screenInset: CGFloat = 16
        static let panelInset: CGFloat = 24
        static let rollGap: CGFloat = 40
    }

    enum Control {
        static let minimumTarget: CGFloat = 44
        static let modeDiameter: CGFloat = 54
        static let shutterDiameter: CGFloat = 74
        static let shutterCore: CGFloat = 60
        static let panelRadius: CGFloat = 16
        static let loupeRadius: CGFloat = 14
    }

    enum Motion {
        static let insertFeedback: Duration = .seconds(1)
        static let shutterHit = 0.035
        static let shutterRelease = 0.16
        static let press = Animation.easeOut(duration: 0.09)
        static let control = Animation.easeOut(duration: 0.15)
        static let fade = Animation.easeOut(duration: 0.18)
        static let stage = Animation.spring(response: 0.48, dampingFraction: 0.9)
        static let loupeEnter = Animation.spring(response: 0.48, dampingFraction: 0.88)
        static let loupeExit = Animation.spring(response: 0.4, dampingFraction: 0.9)
    }
}
