//
//  ListeningViewModel.swift
//  eatios
//
//
//  Created by DevilDI on 2025/12/24.
//  Refactored for Real Sync
//

import SwiftUI
import AVFoundation

@MainActor
class ListeningViewModel: ObservableObject {
    @Published var currentEpisode: TedEpisode?
    @Published var isPlaying: Bool = false
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    

    
    @Published var currentTime: Double = 0
    @Published var transcripts: [TranscriptCue] = []
    @Published var isCalibrated: Bool = false
    
    private var player: AVPlayer?
    private var timeObserver: Any?
    private let parser = TedRSSParser()
    
    func fetchLatestEpisode() {
        isLoading = true
        errorMessage = nil
        transcripts = []
        
        // Caching: Check if we have today's episode
        if loadCache() {
            isLoading = false
            return
        }
        
        Task {
            do {
                if let episode = try await parser.fetchLatestEpisode() {
                    self.currentEpisode = episode
                    self.setupPlayer(url: episode.audioURL)
                    
                    // Fetch Transcripts
                    let cues = try await parser.fetchTranscript(for: episode)
                    await MainActor.run {
                        self.transcripts = cues
                        self.saveCache() // Save after successful fetch
                    }
                } else {
                    self.errorMessage = "No episodes found."
                }
            } catch {
                self.errorMessage = "Failed to load: \(error.localizedDescription)"
            }
            self.isLoading = false
        }
    }
    
    func calibrate() {
        guard let firstCue = transcripts.first else { return }
        
        // Calculate shift needed to make the first cue match the current audio time
        // shift = currentAudioTime - originalFirstCueTime
        let shift = currentTime - firstCue.time
        
        // Apply shift to all cues
        transcripts = transcripts.map { cue in
            TranscriptCue(id: cue.id, time: cue.time + shift, text: cue.text)
        }
        
        isCalibrated = true
        saveCache()
    }

    // MARK: - Caching
    private let cacheKeyInstance = "daily_episode_cache_v2"
    
    struct DailyCache: Codable {
        let date: Date
        let episode: TedEpisode
        let transcripts: [TranscriptCue]
        let isCalibrated: Bool
    }
    
    private func saveCache() {
        guard let episode = currentEpisode else { return }
        let cache = DailyCache(date: Date(), episode: episode, transcripts: transcripts, isCalibrated: isCalibrated)
        if let data = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(data, forKey: cacheKeyInstance)
        }
    }
    
    private func loadCache() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: cacheKeyInstance),
              let cache = try? JSONDecoder().decode(DailyCache.self, from: data) else {
            return false
        }
        
        // Check if cache is from today
        if Calendar.current.isDateInToday(cache.date) {
            self.currentEpisode = cache.episode
            self.transcripts = cache.transcripts
            self.isCalibrated = cache.isCalibrated
            self.setupPlayer(url: cache.episode.audioURL)
            return true
        }
        return false
    }
    
    private func setupPlayer(url: URL) {
        // Cleanup old observer
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
        
        let playerItem = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: playerItem)
        
        // Add Time Observer
        timeObserver = player?.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
            self?.currentTime = time.seconds
        }
        
        NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: playerItem, queue: .main) { [weak self] _ in
            self?.isPlaying = false
            self?.player?.seek(to: .zero)
        }
    }
    
    func togglePlay() {
        guard let player = player else { return }
        
        if isPlaying {
            player.pause()
        } else {
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                try AVAudioSession.sharedInstance().setActive(true)
            } catch {
                print("Failed to set audio session configuration: \(error)")
            }
            player.play()
        }
        isPlaying.toggle()
    }
    
    func seek(by seconds: Double) {
        let newTime = currentTime + seconds
        let time = CMTime(seconds: newTime, preferredTimescale: 600)
        player?.seek(to: time)
    }
    
    func seek(to time: Double) {
        let cmTime = CMTime(seconds: time, preferredTimescale: 600)
        player?.seek(to: cmTime)
    }
}
