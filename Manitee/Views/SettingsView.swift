//
//  SettingsView.swift
//  Manitee
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AddonStore
    @EnvironmentObject private var cast: CastManager
    @EnvironmentObject private var stremio: StremioStore
    @AppStorage("hideNonCastStreams") private var hideNonCastStreams = false
    @State private var showsStremioLogin = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    ManiteeMark(size: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Manitee")
                            .font(.marquee(.title))
                        Text("Your addons, on the big screen.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Version \(version)")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 6)
                .listRowBackground(Color.clear)
            }

            Section {
                if let account = stremio.account {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.email)
                        Text(stremio.isSyncing ? "Syncing library…" : syncText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let error = stremio.errorMessage {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }

                    Button {
                        Task { await stremio.sync() }
                    } label: {
                        HStack {
                            Label("Sync library", systemImage: "arrow.triangle.2.circlepath")
                            Spacer()
                            if stremio.isSyncing {
                                ProgressView()
                                    .controlSize(.small)
                            }
                        }
                    }
                    .disabled(stremio.isSyncing)

                    Button("Sign out", role: .destructive) {
                        stremio.signOut()
                    }
                } else {
                    Button {
                        showsStremioLogin = true
                    } label: {
                        Label("Sign in to Stremio", systemImage: "person.crop.circle.badge.plus")
                    }
                    Text("Bring the movies and series saved in Stremio into your library.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Stremio")
            } footer: {
                Text(stremio.isSignedIn
                    ? "Your Stremio library is read when Manitee opens and whenever you sync."
                    : "Manitee reads your Stremio library; it never changes what is saved there.")
            }

            Section("Chromecast") {
                HStack {
                    Text(cast.deviceName.map { "Casting to \($0)" } ?? "Not connected")
                    Spacer()
                    CastButton()
                        .frame(width: 24, height: 24)
                }
            }

            Section {
                Toggle("Autoplay next episode", isOn: $store.autoplaysNextEpisode)
                Toggle("Hide streams that won't cast", isOn: $hideNonCastStreams)
            } header: {
                Text("Playback")
            } footer: {
                Text("Autoplay queues the next episodes of a season on the TV, so they play on without your phone.")
            }
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $showsStremioLogin) {
            StremioLoginView()
        }
    }

    private var syncText: String {
        guard let date = stremio.lastSynced else { return "Not synced yet" }
        return "Synced \(date.formatted(.relative(presentation: .named)))"
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}
