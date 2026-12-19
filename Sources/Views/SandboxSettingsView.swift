// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 huamidev
import SwiftUI
import UniformTypeIdentifiers

/// App Group 选择与沙盒授权诊断。全部使用原生 Form，不引入自定义卡片。
struct SandboxSettingsView: View {
    @EnvironmentObject private var store: WCLabStore
    @Environment(\.dismiss) private var dismiss
    @State private var customGroup = ""
    @State private var diagnostics: String?
    @State private var isRunning = false
    @State private var copied = false
    @State private var showCarrierPicker = false
    @State private var carrierStatus = WCHotd0gCarrierStatus()
    @State private var carrierMessage: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("Status", value: store.sandboxStatusText)
                LabeledContent("App Group", value: store.appGroupName)
                LabeledContent("Exploit", value: store.escaperMethodTitle)
                LabeledContent("WeChat Container") {
                    Text(store.containerPath.map { ($0 as NSString).lastPathComponent } ?? String(localized: "Not Found"))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            } header: {
                Text("Current")
            }

            Section {
                Picker("Exploit", selection: Binding(
                    get: { store.escaperMethod },
                    set: { store.applyEscaperMethod($0) }
                )) {
                    Text("hotd0g").tag(Int(WCEscaperMethod.hotd0g.rawValue))
                    Text("worse_query").tag(Int(WCEscaperMethod.worseQuery.rawValue))
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Exploit")
            } footer: {
                Text("hotd0g needs no App Group and reaches the WeChat container and Media; it is the default. worse_query goes through an App Group container query and is fixed from iOS 27.3 beta 2. The other one is still tried as a fallback.")
            }


            Section {
                LabeledContent("Carrier", value: carrierStatus)
                Button("Choose Carrier Folder") { showCarrierPicker = true }
                Button("Clear Carrier Folder", role: .destructive) {
                    WCHotd0gClearCarrier()
                    carrierStatus = WCHotd0gCarrierStatus()
                    carrierMessage = nil
                    store.bootstrapEnvironment(showError: false)
                }
                if let carrierMessage {
                    Text(carrierMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("hotd0g Carrier")
            } footer: {
                Text("hotd0g needs a real FileProvider bookmark as its carrier. If iCloud Drive is off or not ready, the built-in CloudDocs carrier fails; pick any folder under On My iPhone or in iCloud Drive instead. Your folder is tried first, CloudDocs stays as the fallback.")
            }

            Section {
                ForEach(store.appGroupCandidates, id: \.self) { group in
                    Button {
                        customGroup = group
                        store.applyAppGroup(group)
                    } label: {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group)
                                    .foregroundStyle(Color(uiColor: .label))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(containerExists(group) ? String(localized: "Container available") : String(localized: "No container"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if group == store.appGroupName {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Candidates")
            } footer: {
                Text("In order: set manually, worked this session, from the signature. Tap one to switch and check again.")
            }

            Section {
                TextField("group.com.example", text: $customGroup)
                    .font(.callout.monospaced())
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                Button("Apply and Check Again") {
                    store.applyAppGroup(customGroup.trimmingCharacters(in: .whitespacesAndNewlines))
                }
                .disabled(customGroup.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Clear Manual Group", role: .destructive) {
                    customGroup = ""
                    store.applyAppGroup(nil)
                }
                .disabled(store.appGroupOverride == nil)
            } header: {
                Text("Set Manually")
            } footer: {
                Text("If your signing tool rewrites or adds the group, enter the group that is actually in effect in the certificate.")
            }

            Section {
                Button(isRunning ? String(localized: "Running Self-Check…") : String(localized: "Run Sandbox Self-Check")) { runDiagnostics() }
                    .disabled(isRunning)
                if let diagnostics {
                    NavigationLink("View Diagnostics") {
                        DiagnosticsTextView(text: diagnostics)
                    }
                    Button(copied ? String(localized: "Copied") : String(localized: "Copy Diagnostics")) {
                        UIPasteboard.general.string = diagnostics
                        copied = true
                        Task {
                            try? await Task.sleep(nanoseconds: 1_200_000_000)
                            copied = false
                        }
                    }
                }
            } header: {
                Text("Diagnostics")
            } footer: {
                Text("The self-check requests an extension for a system folder and for the WeChat container, and lists the result for each group and flag.")
            }
        }
        .navigationTitle("Sandbox")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .onAppear {
            customGroup = store.appGroupOverride ?? ""
            carrierStatus = WCHotd0gCarrierStatus()
            store.refreshAppGroupCandidates()
        }
        .fileImporter(isPresented: $showCarrierPicker,
                      allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url):
                var errorText: NSString?
                if WCHotd0gSetCarrierURL(url, &errorText) {
                    carrierMessage = String(localized: "Carrier folder saved. Checking again…")
                    store.bootstrapEnvironment(showError: false)
                } else {
                    carrierMessage = errorText as String?
                        ?? String(localized: "Could not use that folder as the carrier.")
                }
                carrierStatus = WCHotd0gCarrierStatus()
            case .failure(let error):
                carrierMessage = error.localizedDescription
            }
        }
    }

    private func containerExists(_ group: String) -> Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil
    }

    private func runDiagnostics() {
        isRunning = true
        Task.detached(priority: .userInitiated) {
            let text = WCAppGroupDiagnostics()
            await MainActor.run {
                diagnostics = text
                isRunning = false
            }
        }
    }
}

struct DiagnosticsTextView: View {
    let text: String

    var body: some View {
        ScrollView {
            Text(text)
                .font(.footnote.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    UIPasteboard.general.string = text
                } label: {
                    Image(systemName: "doc.on.doc")
                }
            }
        }
    }
}

struct SandboxTokenView: View {
    @EnvironmentObject private var store: WCLabStore
    @State private var paths: [String] = WCActiveSandboxTokenPaths()
    @State private var statusMessage: String?

    var body: some View {
        List {
            Section {
                Button {
                    pasteFromClipboard()
                } label: {
                    Label("Paste Token from Clipboard", systemImage: "doc.on.clipboard")
                }
                if !paths.isEmpty {
                    Button(role: .destructive) {
                        WCClearSandboxTokens()
                        paths = []
                        statusMessage = String(localized: "Imported tokens cleared.")
                    } label: {
                        Label("Clear Imported Tokens", systemImage: "trash")
                    }
                }
            } header: {
                Text("Activation Helper")
            } footer: {
                Text("Paste a sandbox token copied from Facet or YangJiiii/blobswap (hotd0g helper) so WCLab can run with any Bundle ID without needing the exact profile App ID.")
            }

            if !paths.isEmpty {
                Section("Active Token Paths") {
                    ForEach(paths, id: \.self) { p in
                        Text(p)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Sandbox Token")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { paths = WCActiveSandboxTokenPaths() }
        .alert("WCLab", isPresented: Binding(
            get: { statusMessage != nil },
            set: { if !$0 { statusMessage = nil } }
        )) {
            Button("OK") { statusMessage = nil }
        } message: {
            Text(statusMessage ?? "")
        }
    }

    private func pasteFromClipboard() {
        guard let raw = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            statusMessage = String(localized: "Clipboard is empty.")
            return
        }
        let consumed = WCImportSandboxTokens(raw, nil)
        paths = WCActiveSandboxTokenPaths()
        if consumed > 0 {
            statusMessage = String(localized: "Token imported and activated.")
            store.bootstrapEnvironment(showError: false)
        } else {
            statusMessage = String(localized: "Invalid or expired sandbox token.")
        }
    }
}
