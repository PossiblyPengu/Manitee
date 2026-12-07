//
//  AddonDetailView.swift
//  Manitee
//

import SwiftUI

/// One installed addon: what it provides, where its own settings live, and how to remove it.
struct AddonDetailView: View {
    let base: String
    @EnvironmentObject private var store: AddonStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                if let manifest = store.manifests[base] {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(manifest.name)
                            .font(.marquee(.title2))
                        let line = [manifest.version.map { "Version \($0)" }, manifest.types?.prefix(3).joined(separator: ", ")]
                            .compactMap { $0 }
                            .joined(separator: "  ·  ")
                        if !line.isEmpty {
                            Text(line)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let description = manifest.description {
                            Text(description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if !manifest.provides.isEmpty {
                            Text(manifest.provides.joined(separator: "  ·  "))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                        }
                    }
                    .padding(.vertical, 4)
                } else {
                    Text("This addon hasn't answered yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text(base)
            }

            if store.manifests[base]?.hasSettings == true, let settings = URL(string: "\(base)/configure") {
                Section {
                    Link(destination: settings) {
                        Label("Addon settings", systemImage: "slider.horizontal.3")
                    }
                } footer: {
                    Text("This addon keeps its own settings on its site, where the link opens them.")
                }
            }

            Section {
                Button(role: .destructive) {
                    store.remove(base: base)
                    dismiss()
                } label: {
                    Label("Remove addon", systemImage: "trash")
                }
            }
        }
        .navigationTitle(store.manifests[base]?.name ?? "Addon")
        .navigationBarTitleDisplayMode(.inline)
    }
}
