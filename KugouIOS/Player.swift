import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

final class Player: ObservableObject {
    static let shared = Player()

    @Published var current: Song?
    @Published var playing = false
    @Published var progress: Double = 0
    @Published var currentTime: Int = 0
    @Published var duration: Int = 0
    @Published var showFull = false
    @Published var loading = false

    private var queue: [Song] = []
    private var index = 0
    private let av = AVPlayer()
    private var timer: Timer?
    private var endObserver: NSObjectProtocol?

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
        ) { [weak self] _ in
            self?.next(auto: true)
        }
        setupRemote()
    }

    // MARK: 播放控制

    func play(_ songs: [Song], at: Int = 0) {
        guard !songs.isEmpty, at < songs.count else { return }
        queue = songs
        index = at
        load()
    }

    private func load() {
        let song = queue[index]
        current = song
        loading = true
        progress = 0
        currentTime = 0
        duration = max(song.duration, 0)
        Api.shared.songUrl(hash: song.hash) { [weak self] url in
            guard let self = self else { return }
            self.loading = false
            guard let s = url, let u = URL(string: s) else {
                self.playing = false
                return
            }
            let item = AVPlayerItem(url: u)
            self.av.replaceCurrentItem(with: item)
            self.av.play()
            self.playing = true
            self.startTimer()
            self.updateNowPlaying()
        }
    }

    func toggle() {
        if av.timeControlStatus == .playing {
            av.pause()
            playing = false
        } else {
            av.play()
            playing = true
            startTimer()
        }
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        index = (index + 1) % queue.count
        load()
    }

    func prev() {
        guard !queue.isEmpty else { return }
        index = (index - 1 + queue.count) % queue.count
        load()
    }

    func seek(to ratio: Double) {
        guard let item = av.currentItem else { return }
        let total = item.duration.seconds
        guard total.isFinite, total > 0 else { return }
        av.seek(to: CMTime(seconds: total * ratio, preferredTimescale: 600))
        progress = ratio
        currentTime = Int(total * ratio)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            guard let self = self, let item = self.av.currentItem else { return }
            let total = item.duration.seconds
            let now = self.av.currentTime().seconds
            guard total.isFinite, total > 0, now.isFinite else { return }
            self.progress = min(max(now / total, 0), 1)
            self.currentTime = Int(now)
            self.duration = Int(total)
            self.playing = self.av.timeControlStatus == .playing
        }
    }

    // MARK: 锁屏 / 控制中心

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            self?.av.play()
            self?.playing = true
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            self?.av.pause()
            self?.playing = false
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            self?.prev()
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let self = self,
                  let event = e as? MPChangePlaybackPositionCommandEvent,
                  let item = self.av.currentItem else { return .commandFailed }
            self.av.seek(to: CMTime(seconds: event.positionTime, preferredTimescale: 600))
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let s = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: s.name,
            MPMediaItemPropertyArtist: s.singer,
            MPMediaItemPropertyPlaybackDuration: Double(duration),
        ]
        if let u = URL(string: s.cover), let data = try? Data(contentsOf: u), let img = UIImage(data: data) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

// MARK: - 底部悬浮播放条

struct MiniBar: View {
    @ObservedObject var player = Player.shared
    var body: some View {
        if let s = player.current {
            HStack(spacing: 10) {
                KCover(url: s.cover, size: 38, radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.name).font(.system(size: 13, weight: .semibold))
                        .foregroundColor(T.text).lineLimit(1)
                    Text(s.singer).font(.system(size: 11)).foregroundColor(T.dim).lineLimit(1)
                }
                Spacer(minLength: 4)
                Button { player.toggle() } label: {
                    Image(systemName: player.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .bold)).foregroundColor(T.text)
                        .frame(width: 32, height: 32)
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14, weight: .bold)).foregroundColor(T.text)
                        .frame(width: 30, height: 32)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(T.card.opacity(0.98), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(T.line, lineWidth: 0.6)
            )
            .kShadow()
            .contentShape(Rectangle())
            .onTapGesture { player.showFull = true }
        }
    }
}

// MARK: - 播放页

struct PlayerView: View {
    @ObservedObject var player = Player.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 18, weight: .semibold)).foregroundColor(T.text)
                        .frame(width: 44, height: 44)
                }
                Spacer()
                Text("正在播放").font(.system(size: 13)).foregroundColor(T.dim)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 6)

            Spacer(minLength: 8)
            if let s = player.current {
                KCover(url: s.cover, size: UIScreen.main.bounds.width - 84, radius: 22)
                    .kShadow()
                VStack(spacing: 6) {
                    Text(s.name)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(T.text)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(s.singer).font(.system(size: 13)).foregroundColor(T.dim).lineLimit(1)
                }
                .padding(.horizontal, 30)
                .padding(.top, 26)
            } else {
                T.fill.frame(width: 260, height: 260).cornerRadius(22)
            }
            Spacer(minLength: 8)

            VStack(spacing: 6) {
                Slider(value: Binding(get: { player.progress }, set: { player.seek(to: $0) }), in: 0...1)
                    .tint(T.accent)
                HStack {
                    Text(mmss(player.currentTime))
                    Spacer()
                    Text(mmss(player.duration))
                }
                .font(.system(size: 11)).foregroundColor(T.sub)
            }
            .padding(.horizontal, 26)

            HStack(spacing: 42) {
                Button { player.prev() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 26)).foregroundColor(T.text)
                }
                Button { player.toggle() } label: {
                    ZStack {
                        Circle().fill(T.accent).frame(width: 66, height: 66)
                        Image(systemName: player.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 26, weight: .bold)).foregroundColor(.white)
                    }
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 26)).foregroundColor(T.text)
                }
            }
            .padding(.top, 22)
            .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(T.bg.ignoresSafeArea())
    }
}
