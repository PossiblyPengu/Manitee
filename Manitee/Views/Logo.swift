//
//  Logo.swift
//  Manitee
//

import SwiftUI

/// The Manitee wordmark, set beside a film-reel monogram.
struct ManiteeLogo: View {
    var markSize: CGFloat = 24
    var titleStyle: Font.TextStyle = .title3

    var body: some View {
        HStack(spacing: markSize * 0.34) {
            ManiteeMark(size: markSize)
            Text("Manitee")
                .font(.marquee(titleStyle))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Manitee")
    }
}

/// A reel of film with the M at its centre.
struct ManiteeMark: View {
    var size: CGFloat

    private let ink = Color(red: 0.035, green: 0.055, blue: 0.12)

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.accentColor)
            Circle()
                .strokeBorder(ink.opacity(0.25), lineWidth: size * 0.035)
            reelHoles
            Text("M")
                .font(.system(size: size * 0.48, weight: .black, design: .serif))
                .foregroundStyle(ink)
                .offset(y: -size * 0.015)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var reelHoles: some View {
        ForEach(0..<4, id: \.self) { index in
            Circle()
                .fill(ink.opacity(0.82))
                .frame(width: size * 0.105, height: size * 0.105)
                .offset(y: -size * 0.315)
                .rotationEffect(.degrees(Double(index) * 90))
        }
    }
}
