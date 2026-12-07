//
//  Theme.swift
//  Manitee
//

import SwiftUI

/// The look of the app: a cinema marquee, set in serif on a dark canvas in projector amber.
enum Theme {
    /// The corner shared by posters, panels and the rows that hold them.
    static let corner: CGFloat = 16
    /// The edge kept clear at the sides of a screen's content.
    static let margin: CGFloat = 16
    /// The hairline that separates a panel or a poster from the dark canvas.
    static let edge = Color.white.opacity(0.08)
}

extension Font {
    /// Headings are set in serif, like the type on a printed poster.
    static func marquee(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif).weight(.semibold)
    }
}

extension View {
    /// A dark panel for a card, a hidden row or a group of controls.
    func marqueePanel(_ corner: CGFloat = Theme.corner) -> some View {
        background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Theme.edge)
            }
    }

    /// A list row that shows its own panel instead of the list's.
    func marqueeRow() -> some View {
        listRowInsets(EdgeInsets(top: 5, leading: Theme.margin, bottom: 5, trailing: Theme.margin))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
