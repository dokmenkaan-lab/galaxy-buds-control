//
//  AboutView.swift
//  GalaxyBudsControl
//
//  Clean typographic About screen detailing application metadata, supported
//  Galaxy Buds 2, 3, 4, FE, and Pro models, and transparent documentation of
//  iOS CoreBluetooth / Samsung protocol boundaries.
//

import SwiftUI

public struct AboutView: View {
    @Environment(\.monochromePalette) private var palette
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Minimal Back Header
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Settings")
                                .font(.system(size: 16, weight: .medium))
                        }
                        .foregroundStyle(palette.primary)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.top, 12)
                .padding(.bottom, 22)

                Text("Galaxy Buds Control")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(palette.primary)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)

                Text("Native iOS BLE Controller for Samsung Galaxy Buds 2, 3, 4, FE & Pro Series")
                    .font(.system(size: 15))
                    .foregroundStyle(palette.secondary)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 28)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, 24)

                MinimalSectionHeader("Application")
                MinimalInfoRow("Version", value: appVersionString, monospacedValue: true)
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                MinimalInfoRow("Bluetooth Stack", value: "Public CoreBluetooth (BLE)")
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                MinimalInfoRow("License", value: "MIT Open Source")

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.vertical, 28)

                MinimalSectionHeader("Supported Models", trailing: "\(GalaxyBudsModel.allCases.count)")
                ForEach(GalaxyBudsModel.allCases) { model in
                    MinimalInfoRow(model.displayName, value: model.modelNumber, monospacedValue: true)
                    if model != GalaxyBudsModel.allCases.last {
                        HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                    }
                }

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.vertical, 28)

                MinimalSectionHeader("iOS BLE Protocol Notes")

                VStack(alignment: .leading, spacing: 14) {
                    protocolNote(
                        title: "Direct BLE Controls (Supported)",
                        detail: "ANC, Ambient Sound, Adaptive Mode (Buds3 Pro / Buds4 Pro), ANC Strength, Voice & Siren Detect, Adaptive Volume, 6-preset + 9-band Custom Equalizer, Touch/Pinch Controls, Blade Lights, Find My Earbuds, and Reset are dispatched directly via Samsung's BLE GATT pipe (A7A473E9 / A7A48311) using FD…DD CRC-16/XMODEM frames."
                    )
                    protocolNote(
                        title: "Live Battery, Firmware & RSSI (Supported)",
                        detail: "Left, Right, and Case battery levels are read from Bluetooth Battery Service (0x180F, descriptors 0x2904) and Samsung Easy Setup BLE advertisements (company ID 0x0075). Model and firmware strings are read from Device Information Service (0x180A)."
                    )
                    protocolNote(
                        title: "Inbound Settings Readback (Platform Limit)",
                        detail: "Samsung Galaxy Buds firmware emits live setting state packets (0x60/0x61) over Bluetooth Classic RFCOMM/SPP, which iOS restricts to MFi accessories. The app subscribes to notify characteristic A7A48322 for forward compatibility and caches your last applied settings locally."
                    )
                    protocolNote(
                        title: "Audio Pairing & Firmware Updates",
                        detail: "A2DP audio pairing must be completed in iOS Settings -> Bluetooth. Over-the-air firmware flashing (FOTA) and Samsung Seamless Codec (SSC) are intentionally excluded due to proprietary SPP pipelines."
                    )
                }
                .padding(.horizontal, LayoutMetrics.horizontalPadding)
                .padding(.bottom, 28)

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, 20)

                Text("Galaxy Buds Control is an independent, unofficial open-source project. Not affiliated with, endorsed by, or sponsored by Samsung Electronics or Apple Inc.")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.tertiary)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.bottom, 44)
            }
        }
        .scrollIndicators(.hidden)
        .background(palette.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func protocolNote(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.primary)
            Text(detail)
                .font(.system(size: 14))
                .foregroundStyle(palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var appVersionString: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "2"
        return "\(short) (\(build))"
    }
}
