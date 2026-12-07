//
//  SearchView.swift
//  Manitee
//

import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: AddonStore
    @State private var query = ""
    @State private var results: [MetaPreview] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        Group {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView(
                    "Search your addons",
                    systemImage: "magnifyingglass",
                    description: Text("Movies and series from every addon that supports search.")
                )
            } else if isSearching {
                ProgressView()
            } else if results.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                PosterGrid(items: results)
            }
        }
        .navigationTitle("Search")
        .searchable(text: $query, prompt: "Movies and series")
        .onChange(of: query) { _, newValue in
            runSearch(newValue)
        }
        .metaDestinations()
    }

    private func runSearch(_ text: String) {
        searchTask?.cancel()
        let term = text.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else {
            results = []
            isSearching = false
            return
        }
        isSearching = true
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            let found = await store.search(term)
            guard !Task.isCancelled else { return }
            results = found
            isSearching = false
        }
    }
}
