import AVKit
import SwiftUI

/// Android `MemoryLightbox` 的 iOS 等价实现：图片适配屏幕，视频进入全屏后自动播放并显示系统控制条。
struct MediaPlaybackView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let asset: MediaAssetPart

    @State private var player: AVPlayer?
    @State private var playbackFailed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if asset.type == "video" {
                if let player {
                    VideoPlayer(player: player)
                        .onAppear { player.play() }
                } else if playbackFailed {
                    Text("视频暂时无法播放")
                        .foregroundStyle(.white.opacity(0.8))
                } else {
                    ProgressView().tint(.white)
                }
            } else {
                if let url = playbackURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFit()
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.black.opacity(0.45), in: Circle())
            }
            .padding(20)
        }
        .task(id: asset.id) {
            guard asset.type == "video" else { return }
            guard let url = playbackURL else {
                playbackFailed = true
                return
            }
            let next = AVPlayer(url: url)
            player = next
            next.play()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                player?.pause()
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }

    private var playbackURL: URL? {
        let original = asset.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = asset.previewURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return URL(string: original.isEmpty ? fallback : original)
    }
}
