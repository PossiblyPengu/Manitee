//
//  DiscoverView.swift
//  Manitee
//

import SwiftUI

enum LoadState<Value> {
    case loading
    case loaded(Value)
    case failed
}

struct DiscoverView: View {
    @EnvironmentObject private var store: AddonStore

    var body: some View {
        List {
            if !store.progress.isEmpty {
                Section {
                    ForEach(store.progress) { entry in
                        NavigationLink {
                            StreamsView(
                                type: entry.target.type,
                                videoID: entry.target.videoID,
                                title: entry.target.title,
                                subtitle: entry.target.subtitle,
                                imageURL: entry.target.posterURL,
                                seriesID: entry.target.seriesID,
                                season: entry.target.season,
                                episode: entry.target.episode
                            )
                        } label: {
                            ContinueWatchingRow(entry: entry)
                        }
                        .marqueeRow()
                        .swipeActions {
                            Button(role: .destructive) {
                                store.removeProgress(entry)
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("Continue watching")
                        .font(.marquee(.headline))
                        .textCase(nil)
                        .padding(.horizontal, 4)
                }
            }
            ForEach(store.browsableCatalogs) { row in
                CatalogRowView(row: row)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 22, trailing: 0))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Discover")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ManiteeLogo(markSize: 24, titleStyle: .title3)
            }
            ToolbarItem(placement: .topBarTrailing) {
                CastButton()
                    .frame(width: 24, height: 24)
            }
        }
        .overlay {
            if store.browsableCatalogs.isEmpty {
                ContentUnavailableView(
                    "No catalogs yet",
                    systemImage: "square.stack.3d.up.slash",
                    description: Text("Add an addon in Settings to see its catalogs here.")
                )
            }
        }
        .refreshable { await store.refresh() }
        .metaDestinations()
    }
}

struct CatalogRowView: View {
    let row: CatalogRow
    @State private var state: LoadState<[MetaPreview]> = .loading

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.catalog.name ?? row.catalog.id)
                    .font(.marquee(.title3))
                Text("\(row.addonName) · \(row.catalog.type.capitalized)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)

            switch state {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 180)
            case .failed:
                Text("This catalog didn't load.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            case .loaded(let items):
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 14) {
                        ForEach(items) { item in
                            NavigationLink(value: item) {
                                PosterCard(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard case .loading = state else { return }
        do {
            state = .loaded(try await AddonAPI.catalog(base: row.base, type: row.catalog.type, id: row.catalog.id))
        } catch {
            state = .failed
        }
    }
}


struct ContinueWatchingRow: View {
    let entry: WatchProgress

    var body: some View {
        HStack(spacing: 14) {
            AsyncImage(url: entry.target.posterURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Rectangle().fill(.quaternary)
            }
            .frame(width: 60, height: 90)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.edge)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(entry.target.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if let subtitle = entry.target.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                ProgressView(value: entry.fraction)
                    .tint(Color.accentColor)
                Text(entry.timeLeftText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(10)
        .marqueePanel()
    }
}
