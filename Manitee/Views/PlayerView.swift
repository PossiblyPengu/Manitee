//
//  PlayerView.swift
//  Manitee
//

import AVFoundation
import AVKit
import SwiftUI

/// Plays a stream on this iPhone or iPad, with or without a Chromecast connected, and saves progress as it goes.
struct PlayerView: View {
    let request: PlaybackRequest
    @EnvironmentObject private var store: AddonStore
    @EnvironmentObject private var cast: CastManager
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var ended = false
    @State private var isCasting = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            }
            HStack(spacing: 10) {
                Button {
                    handOver()
                } label: {
                    if isCasting {
                        ProgressView()
                            .padding(12)
                    } else {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.headline)
                            .padding(12)
                    }
                }
                .buttonStyle(.glass)
                .disabled(isCasting)
                .accessibilityLabel(cast.isConnected ? "Play on your TV" : "Choose a TV")

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .padding(12)
                }
                .buttonStyle(.glass)
            }
            .padding()
        }
        .onAppear {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            let player = AVPlayer(url: request.url)
            self.player = player
            player.play()
        }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            saveProgress()
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { notification in
            guard let item = notification.object as? AVPlayerItem, item == player?.currentItem else { return }
            ended = true
            store.finishProgress(request.target)
        }
        .onDisappear {
            saveProgress()
            player?.pause()
        }
    }

    /// Sends what's playing to the TV from where it has got to, or opens the picker of TVs when none is connected.
    /// The player closes once the TV is playing; a TV that doesn't start leaves it playing here.
    private func handOver() {
        guard cast.isConnected else {
            cast.presentDevicePicker()
            return
        }
        let position = player?.currentTime().seconds ?? 0
        isCasting = true
        player?.pause()
        Task {
            if cast.cast(request, from: position), await cast.waitForPlayback() {
                dismiss()
            } else {
                isCasting = false
                player?.play()
            }
        }
    }

    private func saveProgress() {
        guard !ended, let player, let duration = player.currentItem?.duration.seconds,
              duration.isFinite, duration > 0 else { return }
        store.recordProgress(request.target, position: player.currentTime().seconds, duration: duration)
    }
}
