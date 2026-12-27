//
//  HapticFeedbackProtocol.swift
//  GalaxyBudsControl
//
//  Abstraction for subtle Apple-grade tactile feedback across controls and connection events.
//

import Foundation

/// Subtle haptic cues matched to iOS system interaction idioms.
public enum HapticEvent: Sendable {
    case selection
    case lightImpact
    case mediumImpact
    case connectedSuccess
    case disconnectedWarning
    case error
}

/// Main-actor contract for triggering UIKit tactile feedback.
@MainActor
public protocol HapticFeedbackProtocol: AnyObject {
    func trigger(_ event: HapticEvent)
}
