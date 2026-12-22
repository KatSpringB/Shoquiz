//
//  UploadView.swift
//  Git-Y
//
//  Created by kat on 11/26/26.
//


import SwiftUI
import AppKit

struct UploadView: View {
    @Bindable var model: PublisherModel
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var savedPassword = false
    @State private var dropTargeted = false

    private var ready: Bool {
        guard model.uploadFile != nil, model.busy == nil else { return false }
        switch model.uploadAuth {
        case .apiKey:
            return model.apiKeyID != nil
        case .appleID:
            return !model.appleID.trimmed.isEmpty && (!password.isEmpty || savedPassword)
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Upload to App Store Connect").font(.title2.weight(.semibold))
                Spacer()
                if let busy = model.busy {
                    ProgressView().controlSize(.small)
                    Text(busy).font(.caption).foregroundStyle(.secondary)
                }
                Button("Done") { dismiss() }.buttonStyle(.glass)
            }

            buildCard
            authCard

            HStack {
                Spacer()
                Button {
                    Task { await model.upload(validateOnly: true, password: password) }
                } label: {
                    Label("Validate", systemImage: "checkmark.seal")
                }
                .buttonStyle(.glass)

                Button {
                    Task { await model.upload(validateOnly: false, password: password) }
                } label: {
                    Label("Upload", systemImage: "icloud.and.arrow.up")
                }
                .buttonStyle(.glassProminent)
            }
            .controlSize(.large)
            .disabled(!ready)

            logCard
        }
        .padding(20)
        .frame(minWidth: 640, minHeight: 740)
        .onAppear { refreshSaved() }
        .onChange(of: model.appleID) { refreshSaved() }
        .onDisappear { model.persistUploadSettings() }
    }

    private func refreshSaved() {
        let id = model.appleID.trimmed
        savedPassword = !id.isEmpty && KeychainStore.load(account: id) != nil
    }

    // MARK: Build

    private var buildCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Build").font(.headline)

            HStack(spacing: 12) {
                Image(systemName: model.uploadFile == nil ? "shippingbox" : "shippingbox.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 2) {
                    Text(model.uploadFile?.lastPathComponent ?? "Drop an .ipa here")
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    if let f = model.uploadFile {
                        Text(f.deletingLastPathComponent().path)
                            .font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer()

                if let last = model.lastIPA, last != model.uploadFile {
                    Button("Use Last Build") { model.setUploadFile(last) }
                        .buttonStyle(.glass)
                }
                Button("Choose…") { model.chooseUploadFile() }
                    .buttonStyle(.glass)
            }
            .padding(12)
            .background(dropTargeted ? Color.accentColor.opacity(0.18) : Color.clear, in: .rect(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5]))
                    .foregroundStyle(.secondary.opacity(0.6))
            )
            .dropDestination(for: URL.self) { urls, _ in
                model.setUploadFile(urls.first)
                return true
            } isTargeted: { dropTargeted = $0 }

            Picker("Platform", selection: $model.uploadPlatform) {
                ForEach(UploadPlatform.allCases) { Text($0.label).tag($0) }
            }
            .frame(width: 260)
        }
        .uploadCard()
    }

    // MARK: Sign in

    private var authCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sign in").font(.headline)

            GlassPicker(
                selection: $model.uploadAuth,
                items: [
                    (UploadAuth.apiKey, "API Key"),
                    (UploadAuth.appleID, "Apple ID")
                ]
            )

            switch model.uploadAuth {
            case .apiKey:
                HStack(spacing: 10) {
                    Button("Choose .p8 Key…") { model.chooseAPIKey() }
                        .buttonStyle(.glass)
                    Text(model.apiKeyPath.isEmpty
                         ? "No key selected"
                         : (model.apiKeyPath as NSString).lastPathComponent)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                if !model.apiKeyPath.isEmpty, model.apiKeyID == nil {
                    Text("The key file must be named AuthKey_<KeyID>.p8, which is the name Apple gives it when you download it.")
                        .font(.caption).foregroundStyle(.orange)
                }
                TextField("Issuer ID (leave blank for individual keys)", text: $model.issuerID)
                    .textFieldStyle(.roundedBorder)
                Text("Create a key in App Store Connect under Users and Access, Integrations. It needs the App Manager role or higher.")
                    .font(.caption).foregroundStyle(.secondary)

            case .appleID:
                TextField("Apple ID email", text: $model.appleID)
                    .textFieldStyle(.roundedBorder)
                SecureField(savedPassword ? "App-specific password (saved in Keychain)" : "App-specific password",
                            text: $password)
                    .textFieldStyle(.roundedBorder)
                HStack(spacing: 8) {
                    Button("Save to Keychain") {
                        if KeychainStore.save(password, account: model.appleID.trimmed) {
                            password = ""
                            refreshSaved()
                        }
                    }
                    .disabled(password.isEmpty || model.appleID.trimmed.isEmpty)

                    if savedPassword {
                        Button("Remove Saved") {
                            KeychainStore.delete(account: model.appleID.trimmed)
                            refreshSaved()
                        }
                    }
                }
                .buttonStyle(.glass)
                .controlSize(.small)

                TextField("Provider short name (only if you're on several teams)", text: $model.ascProvider)
                    .textFieldStyle(.roundedBorder)
                Text("Make an app-specific password at account.apple.com. Your normal Apple ID password won't work.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .uploadCard()
    }

    // MARK: Output

    private var logCard: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: model.log.isEmpty ? "Output will appear here." : String(model.log.suffix(12_000)))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(model.log.isEmpty ? .secondary : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(12)
            }
            .onChange(of: model.log) { proxy.scrollTo("end", anchor: .bottom) }
        }
        .frame(maxHeight: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}

private extension View {
    func uploadCard() -> some View {
        self.padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}
