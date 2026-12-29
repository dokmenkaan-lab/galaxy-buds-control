//
//  HapticEngine.swift
//  GalaxyBudsControl
//
//  Subtle UIKit haptic feedback engine tuned for refined Apple-style interactions.
//

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Production haptic engine wrapping UIKit (iOS) or AppKit (macOS) tactile feedback on the main actor.
@MainActor
public final class HapticEngine: HapticFeedbackProtocol {
    #if os(iOS)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let lightImpactGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpactGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let notificationGenerator = UINotificationFeedbackGenerator()
    #endif

    public init() {}

    public func trigger(_ event: HapticEvent) {
        #if os(iOS)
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
        #elseif os(macOS)
        let pattern: NSHapticFeedbackManager.FeedbackPattern
        switch event {
        case .selection:
            pattern = .alignment
        case .lightImpact, .mediumImpact, .connectedSuccess:
            pattern = .generic
        case .disconnectedWarning, .error:
            pattern = .levelChange
        }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .default)
        #endif
    }
}
