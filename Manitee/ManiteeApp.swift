//
//  ManiteeApp.swift
//  Manitee
//

import SwiftUI

@main
struct ManiteeApp: App {
    @StateObject private var store = AddonStore()
    @StateObject private var cast = CastManager()
    @StateObject private var stremio = StremioStore()

    init() {
        CastManager.configure()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(cast)
                .environmentObject(stremio)
        }
    }
}
