//
//  Components.swift
//  Manitee
//

import GoogleCast
import SwiftUI

struct PosterCard: View {
    let item: MetaPreview
    @EnvironmentObject private var store: AddonStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: item.posterURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Rectangle()
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "film")
                            .foregroundStyle(.secondary)
                    }
            }
            .frame(width: 120, height: 180)
            .clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .strokeBorder(Theme.edge)
            }
            .overlay(alignment: .topTrailing) {
                if store.isWatched(type: item.type, id: item.id) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .green)
                        .padding(6)
                }
            }

            Text(item.name)
                .font(.marquee(.caption))
                .lineLimit(2)
                .frame(width: 120, alignment: .leading)
        }
    }
}

struct PosterGrid: View {
    let items: [MetaPreview]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 18)], spacing: 22) {
                ForEach(items) { item in
                    NavigationLink(value: item) {
                        PosterCard(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
    }
}

extension View {
    func metaDestinations() -> some View {
        navigationDestination(for: MetaPreview.self) { DetailView(preview: $0) }
    }
}

/// The Google Cast button; tapping it opens the framework's device picker.
struct CastButton: UIViewRepresentable {
    func makeUIView(context: Context) -> GCKUICastButton {
        GCKUICastButton(frame: CGRect(x: 0, y: 0, width: 24, height: 24))
    }

    func updateUIView(_ uiView: GCKUICastButton, context: Context) {}
}

/// Shown above the tab bar while a Chromecast session is active.
struct CastBar: View {
    @EnvironmentObject private var cast: CastManager

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                if let notice = cast.notice {
                    Text(notice)
                        .font(.caption)
                        .foregroundStyle(.tint)
                        .lineLimit(1)
                } else {
                    Text("Casting")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(cast.deviceName ?? "Chromecast")
                    .font(.marquee(.subheadline))
                    .lineLimit(1)
            }
            Spacer()
            Button {
                cast.showControls()
            } label: {
                Image(systemName: "rectangle.expand.vertical")
            }
            Button {
                cast.stop()
            } label: {
                Image(systemName: "stop.fill")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
    }
}
