//
//  FindMyEarbudsSectionView.swift
//  GalaxyBudsControl
//
//  Interactive Find My Earbuds acoustic chirp controller (0xA0 / 0xA1 / 0xA2)
//  with subtle monochrome concentric acoustic rings and Left/Right mute controls.
//

import SwiftUI

public struct FindMyEarbudsSectionView: View {
    @Environment(\.monochromePalette) private var palette
    private let session: BudsSessionViewModel

    @State private var pulseActive = false

    public init(session: BudsSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        let find = session.controls.findMyEarbuds

        VStack(alignment: .leading, spacing: 14) {
            MinimalSectionHeader(
                "Find My Earbuds",
                trailing: find.isSearching ? "Ringing" : nil
            )

            VStack(spacing: 16) {
                if find.isSearching {
                    // Subtle monochrome acoustic ring indicator
                    ZStack {
                        ForEach(0..<3, id: \.self) { index in
                            Circle()
                                .stroke(palette.primary.opacity(0.24 - Double(index) * 0.06), lineWidth: 1)
                                .frame(width: CGFloat(44 + index * 24), height: CGFloat(44 + index * 24))
                                .scaleEffect(pulseActive ? 1.18 : 0.90)
                                .opacity(pulseActive ? 0.12 : 0.85)
                                .animation(
                                    .easeInOut(duration: 1.35)
                                        .repeatForever(autoreverses: true)
                                        .delay(Double(index) * 0.18),
                                    value: pulseActive
                                )
                        }

                        Image(systemName: "speaker.wave.3")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(palette.primary)
                    }
                    .frame(height: 98)
                    .onAppear { pulseActive = true }
                    .onDisappear { pulseActive = false }
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))

                    // Independent Left / Right Mute Controls (0xA2)
                    HStack(spacing: 10) {
                        muteButton(side: .left, isMuted: find.leftMuted)
                        muteButton(side: .right, isMuted: find.rightMuted)
                    }
                    .transition(.opacity)
                } else {
                    Text("Play an escalating chirp tone from your earbuds to locate them nearby. Remove earbuds from your ears before starting.")
                        .font(.system(size: 14))
                        .foregroundStyle(palette.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button(find.isSearching ? "Stop Ringing" : "Play Sound") {
                    if find.isSearching {
                        session.stopFindMyEarbuds()
                    } else {
                        session.startFindMyEarbuds()
                    }
                }
                .buttonStyle(MonochromePrimaryButtonStyle())
                .disabled(!session.canSendCommands)
            }
            .padding(.horizontal, LayoutMetrics.horizontalPadding)
        }
        .opacity(session.canSendCommands ? 1.0 : 0.45)
        .animation(Motion.sheetSpring, value: find.isSearching)
    }

    private func muteButton(side: EarbudSide, isMuted: Bool) -> some View {
        Button {
            session.toggleFindMute(side: side)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isMuted ? "speaker.slash" : "speaker.wave.2")
                    .font(.system(size: 13, weight: .medium))
                Text(isMuted ? "\(side.title) Muted" : "Mute \(side.title)")
                    .font(.system(size: 14, weight: .medium))
            }
            .foregroundStyle(isMuted ? palette.inversePrimary : palette.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(
                Capsule(style: .continuous)
                    .fill(isMuted ? palette.primary : palette.controlTrack)
            )
        }
        .buttonStyle(.plain)
        .disabled(!session.canSendCommands)
    }
}
