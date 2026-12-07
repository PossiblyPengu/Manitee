//
//  AddonsView.swift
//  Manitee
//

import SwiftUI

/// The installed addons and the ones the app offers, to install in one tap.
struct AddonsView: View {
    @EnvironmentObject private var store: AddonStore
    @State private var showsBrowse = true
    @State private var isAdding = false
    @State private var installing: String?
    @State private var error: String?
    @State private var editMode: EditMode = .inactive

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Addons")
                    .font(.largeTitle.bold())
                Text("Install addons to get more content, metadata and streaming sources.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Theme.margin)

            Picker("Show", selection: $showsBrowse) {
                Text("Installed").tag(false)
                Text("Browse").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Theme.margin)

            if showsBrowse {
                browse
            } else {
                installed
            }
        }
        .padding(.top, 10)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $isAdding) {
            AddAddonView()
        }
    }

    private var browse: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                ForEach(suggestedAddons) { addon in
                    browseCard(addon)
                }

                if let error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
    }

    private func browseCard(_ addon: SuggestedAddon) -> some View {
        HStack(alignment: .top, spacing: 14) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(addon.tint.opacity(0.16))
                .frame(width: 56, height: 56)
                .overlay {
                    Image(systemName: addon.symbol)
                        .font(.title2)
                        .foregroundStyle(addon.tint)
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(addon.name)
                    .font(.headline)
                Text(addon.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(addon.provides.joined(separator: "  ·  "))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.top, 3)
            }

            Spacer(minLength: 4)

            addButton(addon)
        }
        .padding(14)
        .marqueePanel(20)
    }

    @ViewBuilder
    private func addButton(_ addon: SuggestedAddon) -> some View {
        if store.bases.contains(addon.base) {
            Label("Added", systemImage: "checkmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.green)
                .padding(.vertical, 8)
        } else if installing == addon.base {
            ProgressView()
                .frame(width: 78, height: 36)
        } else {
            Button {
                install(addon)
            } label: {
                Text("Add")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.accentColor))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(installing != nil)
        }
    }

    private var installed: some View {
        List {
            Section {
                ForEach(store.bases, id: \.self) { base in
                    NavigationLink {
                        AddonDetailView(base: base)
                    } label: {
                        addonRow(base)
                    }
                }
                .onDelete { store.remove(at: $0) }
                .onMove { store.move(fromOffsets: $0, toOffset: $1) }
            } header: {
                HStack {
                    Text("Installed")
                        .textCase(nil)
                    Spacer()
                    Button(editMode == .active ? "Done" : "Edit") {
                        withAnimation {
                            editMode = editMode == .active ? .inactive : .active
                        }
                    }
                    .font(.subheadline)
                }
            } footer: {
                Text("Addons are asked in this order, so the first one that has a stream for a title is the one offered first.")
            }

            Section {
                Button {
                    isAdding = true
                } label: {
                    Label("Add addon by link", systemImage: "plus")
                }
            } footer: {
                Text("Paste an addon's manifest link, such as https://v3-cinemeta.strem.io/manifest.json.")
            }
        }
        .environment(\.editMode, $editMode)
    }

    private func addonRow(_ base: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(store.manifests[base]?.name ?? "Not loaded")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let version = store.manifests[base]?.version {
                    Text(version)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Text(base)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
    }

    private func install(_ addon: SuggestedAddon) {
        installing = addon.base
        error = nil
        Task {
            do {
                try await store.install(addon.base)
            } catch {
                self.error = "\(addon.name) couldn't be added. \(error.localizedDescription)"
            }
            installing = nil
        }
    }
}

/// An addon the Browse list offers, by the address of its manifest.
private struct SuggestedAddon: Identifiable {
    let name: String
    let summary: String
    let base: String
    let provides: [String]
    let symbol: String
    let tint: Color

    var id: String { base }
}

/// The well-known addons the app offers by name, so nobody has to paste a link to get started.
private let suggestedAddons: [SuggestedAddon] = [
    SuggestedAddon(
        name: "Cinemeta",
        summary: "Catalogs and details from IMDb",
        base: "https://v3-cinemeta.strem.io",
        provides: ["Catalogs", "Details", "Streams", "Subtitles"],
        symbol: "film.fill",
        tint: .orange
    ),
    SuggestedAddon(
        name: "OpenSubtitles",
        summary: "Subtitles in every language",
        base: "https://opensubtitles-v3.strem.io",
        provides: ["Subtitles", "Details", "Catalogs"],
        symbol: "captions.bubble.fill",
        tint: .orange
    ),
    SuggestedAddon(
        name: "Torrentio",
        summary: "Streams from torrents",
        base: "https://torrentio.strem.fun",
        provides: ["Streams", "Catalogs", "Details", "Subtitles"],
        symbol: "arrow.down.circle.fill",
        tint: .green
    ),
    SuggestedAddon(
        name: "YouTube",
        summary: "Video search and playback",
        base: "https://v3-youtube.strem.io",
        provides: ["Streams", "Catalogs", "Details"],
        symbol: "play.rectangle.fill",
        tint: .red
    )
]

/// Adds an addon by the link to its manifest.
struct AddAddonView: View {
    @EnvironmentObject private var store: AddonStore
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var isAdding = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Addon manifest URL", text: $address)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.done)
                        .onSubmit { add() }
                } footer: {
                    Text("Paste an addon's manifest link, such as https://v3-cinemeta.strem.io/manifest.json. Catalogs, search, details and streams all come from the addons you add.")
                }

                if let error {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add addon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add)
                        .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty || isAdding)
                }
            }
        }
    }

    private func add() {
        let link = address
        isAdding = true
        error = nil
        Task {
            do {
                try await store.install(link)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
            isAdding = false
        }
    }
}
