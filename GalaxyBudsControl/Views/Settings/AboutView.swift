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

                #if os(macOS)
                Text("Native macOS RFCOMM & BLE Controller for Samsung Galaxy Buds 2, 3, 4, FE, Core & Pro Series")
                    .font(.system(size: 15))
                    .foregroundStyle(palette.secondary)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                #else
                Text("Native iOS BLE Controller for Samsung Galaxy Buds 2, 3, 4, FE, Core & Pro Series")
                    .font(.system(size: 15))
                    .foregroundStyle(palette.secondary)
                    .padding(.horizontal, LayoutMetrics.horizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                #endif

                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding, trailingInset: LayoutMetrics.horizontalPadding)
                    .padding(.bottom, 24)

                MinimalSectionHeader("Application")
                MinimalInfoRow("Version", value: appVersionString, monospacedValue: true)
                HairlineDivider(leadingInset: LayoutMetrics.horizontalPadding)
                #if os(macOS)
                MinimalInfoRow("Bluetooth Stack", value: "IOBluetooth RFCOMM + CoreBluetooth BLE")
                #else
                MinimalInfoRow("Bluetooth Stack", value: "Public CoreBluetooth (BLE)")
                #endif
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

                #if os(macOS)
                MinimalSectionHeader("macOS Bluetooth Protocol Notes")
                #else
                MinimalSectionHeader("iOS BLE Protocol Notes")
                #endif

                VStack(alignment: .leading, spacing: 14) {
                    #if os(macOS)
                    protocolNote(
                        title: "Full Bidirectional RFCOMM/SPP (All 10 Models)",
                        detail: "On macOS, Galaxy Buds Control connects directly over IOBluetooth RFCOMM/SPP (2E73A4AD & 00001101) for full live 0x60/0x61 state sync and controls across Galaxy Buds Pro, Buds2, Buds2 Pro, Buds FE, Buds Core, Buds3, Buds3 Pro, Buds3 FE, Buds4, and Buds4 Pro."
                    )
                    protocolNote(
                        title: "CoreBluetooth BLE Fallback & Broadcast Battery",
                        detail: "When a paired Classic RFCOMM socket is unavailable or earbuds use LE Audio, the app automatically falls back to Samsung's BLE GATT service (A7A473E9) and harvests live Left/Right/Case battery from 0x0075 advertisements."
                    )
                    #else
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
                        detail: "Samsung Galaxy Buds firmware emits live setting state packets (0x60/0x61) over Bluetooth Classic RFCOMM/SPP, which iOS restricts to MFi accessories. The app caches your last applied settings locally."
                    )
                    #endif
                    protocolNote(
                        title: "Audio Pairing & Firmware Updates",
                        detail: "A2DP audio pairing must be completed in System Bluetooth Settings. Over-the-air firmware flashing (FOTA) and Samsung Seamless Codec (SSC) are intentionally excluded."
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
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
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
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.5"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "7"
        return "\(short) (\(build))"
    }
}
