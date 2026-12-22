//
//  BranchManagerView.swift
//  Git-Y
//
//  Created by kat on 11/25/26.
//


import SwiftUI
import AppKit

struct BranchManagerView: View {
    let model: PublisherModel
    @Environment(\.dismiss) private var dismiss

    @State private var version = ""
    @State private var startPoint = ""
    @State private var tagIt = true
    @State private var publish = true
    @State private var switchAfter = false

    @State private var filter = ""
    @State private var tagText = ""
    @State private var pushTag = true
    @State private var pendingDelete: BranchInfo?

    private var visible: [BranchInfo] {
        let f = filter.trimmed.lowercased()
        return model.branchInfos.filter { f.isEmpty || $0.name.lowercased().contains(f) }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Branches").font(.title2.weight(.semibold))
                Spacer()
                if let busy = model.busy {
                    ProgressView().controlSize(.small)
                    Text(busy).font(.caption).foregroundStyle(.secondary)
                }
                Button("Done") { dismiss() }.buttonStyle(.glass)
            }

            newBranchCard
            listCard
            tagCard
        }
        .padding(20)
        .frame(minWidth: 600, minHeight: 680)
        .task { await model.loadBranchInfos() }
        .confirmationDialog(
            pendingDelete.map { "Delete \($0.name)?" } ?? "Delete branch?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { b in
            if b.isLocal {
                Button("Delete Local Branch", role: .destructive) {
                    Task { await model.deleteBranch(b, force: false, remote: false) }
                }
                Button("Force Delete Local (discard unmerged commits)", role: .destructive) {
                    Task { await model.deleteBranch(b, force: true, remote: false) }
                }
            }
            if b.isRemote {
                Button(b.isLocal ? "Delete Local and on GitHub" : "Delete on GitHub", role: .destructive) {
                    Task { await model.deleteBranch(b, force: true, remote: true) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { b in
            Text("Safe delete refuses if \(b.name) has commits that were never merged (common for release branches with hotfixes). Force delete throws those commits away.")
        }
    }

    // MARK: New release branch

    private var newBranchCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("New release branch").font(.headline)
            Text("Cut a branch for the version you just published (e.g. 1.4) so you can keep working on \(model.branch.isEmpty ? "latest" : model.branch) and come back for 1.4.1.")
                .font(.caption).foregroundStyle(.secondary)

            HStack(spacing: 10) {
                TextField("Version / branch name (e.g. 1.4)", text: $version)
                    .textFieldStyle(.plain)
                    .padding(8)
                    .glassEffect(.regular, in: .rect(cornerRadius: 10))

                HStack(spacing: 4) {
                    TextField("From (blank = current commit)", text: $startPoint)
                        .textFieldStyle(.plain)
                    Menu {
                        ForEach(model.branchInfos.filter(\.isLocal)) { b in
                            Button(b.name) { startPoint = b.name }
                        }
                        Divider()
                        Button("Current commit") { startPoint = "" }
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                .padding(8)
                .glassEffect(.regular, in: .rect(cornerRadius: 10))
            }

            HStack(spacing: 16) {
                Toggle("Tag \(model.defaultTag(for: version.trimmed.isEmpty ? "1.4" : version))", isOn: $tagIt)
                Toggle("Push to GitHub", isOn: $publish)
                Toggle("Switch to it", isOn: $switchAfter)
                Spacer()
                Button("Create Branch") {
                    Task {
                        let ok = await model.createBranch(
                            name: version, from: startPoint,
                            switchTo: switchAfter, tag: tagIt, publish: publish
                        )
                        if ok { version = ""; startPoint = "" }
                    }
                }
                .buttonStyle(.glassProminent)
                .disabled(version.trimmed.isEmpty || model.busy != nil)
            }
            .toggleStyle(.checkbox)
        }
        .glassCard()
    }

    // MARK: Branch list

    private var listCard: some View {
        VStack(spacing: 0) {
            TextField("Filter branches", text: $filter)
                .textFieldStyle(.plain)
                .padding(8)
                .glassEffect(.regular, in: .rect(cornerRadius: 10))
                .padding(12)

            if !model.files.isEmpty {
                Label("You have \(model.files.count) uncommitted change\(model.files.count == 1 ? "" : "s"). Commit them before switching branches.",
                      systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.bottom, 8)
            }

            List(visible) { b in row(b) }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
        }
        .frame(maxHeight: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    private func row(_ b: BranchInfo) -> some View {
        HStack(spacing: 10) {
            Image(systemName: b.isCurrent ? "checkmark.circle.fill" : "arrow.triangle.branch")
                .foregroundStyle(b.isCurrent ? Color.green : Color.secondary)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(b.name).fontWeight(b.isCurrent ? .semibold : .regular)
                    if !b.isLocal { pill("GitHub only") }
                    else if !b.isRemote { pill("Local only") }
                    if b.ahead > 0 { pill("\(b.ahead)↑") }
                    if b.behind > 0 { pill("\(b.behind)↓") }
                }
                Text("\(b.subject) · \(b.date)")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }

            Spacer()

            if !b.isCurrent {
                Button("Switch") { Task { await model.switchBranch(b.name) } }
                    .buttonStyle(.glass).controlSize(.small)
                    .disabled(model.busy != nil)
            }

            Menu {
                Button("Merge into \(model.branch)") { Task { await model.merge(b) } }
                    .disabled(b.isCurrent || model.busy != nil)
                Button("Copy Name") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(b.name, forType: .string)
                }
                Divider()
                Button("Delete…", role: .destructive) { pendingDelete = b }
                    .disabled(b.isCurrent)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 2)
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(.quaternary, in: .capsule)
    }

    // MARK: Tag

    private var tagCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tag \(model.branch.isEmpty ? "current commit" : model.branch)").font(.headline)
            HStack(spacing: 10) {
                TextField("e.g. v1.4.1", text: $tagText)
                    .textFieldStyle(.plain)
                    .padding(8)
                    .glassEffect(.regular, in: .rect(cornerRadius: 10))
                Toggle("Push", isOn: $pushTag).toggleStyle(.checkbox)
                Button("Tag") {
                    Task {
                        if await model.tagHead(tagText, push: pushTag) { tagText = "" }
                    }
                }
                .buttonStyle(.glass)
                .disabled(tagText.trimmed.isEmpty || model.busy != nil)
            }
        }
        .glassCard()
    }
}

private extension View {
    func glassCard() -> some View {
        self.padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}
