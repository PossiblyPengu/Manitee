//
//  ContentView.swift
//  Manitee
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: AddonStore
    @EnvironmentObject private var cast: CastManager
    @EnvironmentObject private var stremio: StremioStore

    var body: some View {
        TabView {
            Tab("Discover", systemImage: "tv") {
                NavigationStack {
                    DiscoverView()
                }
            }
            Tab("Search", systemImage: "magnifyingglass", role: .search) {
                NavigationStack {
                    SearchView()
                }
            }
            Tab("Addons", systemImage: "puzzlepiece.extension") {
                NavigationStack {
                    AddonsView()
                }
            }
            Tab("Library", systemImage: "books.vertical") {
                NavigationStack {
                    LibraryView()
                }
            }
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack {
                    SettingsView()
                }
            }
        }
        .castAccessory(cast.deviceName != nil)
        .task {
            await store.refresh()
            await stremio.syncIfSignedIn()
        }
        .onAppear { cast.start(recordingProgressTo: store) }
    }
}

private extension View {
    /// The bottom accessory exists only while a Chromecast is connected.
    @ViewBuilder
    func castAccessory(_ active: Bool) -> some View {
        if active {
            tabViewBottomAccessory { CastBar() }
        } else {
            self
        }
    }
}
