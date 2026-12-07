//
//  LibraryView.swift
//  Manitee
//

import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var store: AddonStore
    @EnvironmentObject private var stremio: StremioStore

    private var items: [MetaPreview] {
        var seen = Set(store.library.map { "\($0.type)|\($0.id)" })
        return store.library + stremio.library.filter {
            seen.insert("\($0.type)|\($0.id)").inserted
        }
    }

    var body: some View {
        Group {
            if items.isEmpty {
                if stremio.isSyncing {
                    ProgressView("Syncing Stremio library…")
                } else {
                    ContentUnavailableView(
                        "Your library is empty",
                        systemImage: "books.vertical",
                        description: Text(stremio.isSignedIn
                            ? "Save a movie or series from its page to find it here."
                            : "Save a movie or series, or sign in to Stremio in Settings to bring your library here.")
                    )
                }
            } else {
                PosterGrid(items: items)
            }
        }
        .navigationTitle("Library")
        .metaDestinations()
    }
}
