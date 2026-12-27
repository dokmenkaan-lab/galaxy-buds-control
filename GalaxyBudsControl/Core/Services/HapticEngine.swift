//
//  HapticEngine.swift
//  GalaxyBudsControl
//
//  Subtle UIKit haptic feedback engine tuned for refined Apple-style interactions.
//

import UIKit

/// Production haptic engine wrapping UIKit feedback generators on the main actor.
@MainActor
public final class HapticEngine: HapticFeedbackProtocol {
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let lightImpactGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpactGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let notificationGenerator = UINotificationFeedbackGenerator()

    public init() {}

    public func trigger(_ event: HapticEvent) {
        switch event {
        case .selection:
            selectionGenerator.prepare()
            selectionGenerator.selectionChanged()
        case .lightImpact:
            lightImpactGenerator.prepare()
            lightImpactGenerator.impactOccurred(intensity: 0.72)
        case .mediumImpact:
            mediumImpactGenerator.prepare()
            mediumImpactGenerator.impactOccurred(intensity: 0.85)
        case .connectedSuccess:
            notificationGenerator.prepare()
            notificationGenerator.notificationOccurred(.success)
        case .disconnectedWarning:
            notificationGenerator.prepare()
            notificationGenerator.notificationOccurred(.warning)
        case .error:
            notificationGenerator.prepare()
            notificationGenerator.notificationOccurred(.error)
        }
    }
}
