//
//  ListeningView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI

struct ListeningView: View {
    @StateObject private var viewModel = ListeningViewModel()
    @State private var rotationAngle: Double = 0
    private let timer = Timer.publish(every: 0.02, on: .main, in: .common).autoconnect()
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Top Area: Vinyl & Title
                ZStack {
                    Color(UIColor(red: 0.96, green: 0.96, blue: 0.96, alpha: 1.0)) // F5F5F5
                        .ignoresSafeArea()
                    
                    if viewModel.isLoading {
                        ProgressView("Loading TED...")
                    } else if viewModel.errorMessage != nil {
                        Text("暂无内容")
                            .padding()
                            .onTapGesture {
                                viewModel.fetchLatestEpisode()
                            }
                    } else {
                        VStack(spacing: 20) {
                            // 1. Vinyl Record (Top)
                            VinylRecordView(isPlaying: $viewModel.isPlaying, rotationAngle: $rotationAngle, episode: viewModel.currentEpisode) { seekTime in
                                viewModel.seek(by: seekTime)
                            }
                                .frame(width: 200, height: 200)
                                .onTapGesture {
                                    viewModel.togglePlay()
                                }
                            
                            // 2. Title (Below Vinyl)
                            Text(viewModel.currentEpisode?.title ?? "TED Talks")
                                .font(.headline)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                                .lineLimit(2)
                        }
                        .padding(.vertical)
                    }
                }
                .frame(height: 350)
                
                // Bottom Area: Synced Transcript
                ScrollViewReader { proxy in
                    List {
                        ForEach(Array(viewModel.transcripts.enumerated()), id: \.offset) { index, item in
                            let nextTime = index + 1 < viewModel.transcripts.count ? viewModel.transcripts[index + 1].time : Double.infinity
                            let isCurrent = viewModel.currentTime >= item.time && viewModel.currentTime < nextTime
                            
                            // Only highlight if calibrated
                            let shouldHighlight = isCurrent && viewModel.isCalibrated
                            
                            Text(item.text)
                                .font(.body)
                                .foregroundColor(shouldHighlight ? .red : .primary)
                                .padding(.vertical, 4)
                                .onTapGesture {
                                    viewModel.seek(to: item.time)
                                }
                                .id(index) // For scrolling
                                .animation(.easeInOut, value: isCurrent)
                                .onChange(of: isCurrent) { active in
                                    // Only auto-scroll if calibrated
                                    if active && viewModel.isCalibrated {
                                        withAnimation {
                                            proxy.scrollTo(index, anchor: .center)
                                        }
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("每日听力")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(viewModel.isCalibrated ? "已校准" : "校准") {
                        viewModel.calibrate()
                    }
                    .font(.headline) // Match title weight
                    .foregroundColor(.primary) // Match title color
                }
            }
            .onAppear {
                viewModel.fetchLatestEpisode()
            }
            .onReceive(timer) { _ in
                if viewModel.isPlaying {
                    rotationAngle += 1
                }
            }
        }
    }
}

struct VinylRecordView: View {
    @Binding var isPlaying: Bool
    @Binding var rotationAngle: Double
    var episode: TedEpisode?
    var onSeek: (Double) -> Void
    
    @State private var lastAngle: Double?
    
    var body: some View {
        ZStack {
            // Vinyl Disc
            Circle()
                .fill(Color.black)
            
            // Vinyl Grooves (Mock)
            ForEach(1...5, id: \.self) { i in
                Circle()
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    .frame(width: CGFloat(240 - i * 20))
            }
            
            // Cover Art
            if let url = episode?.imageURL {
                CachedAsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.blue
                }
                .frame(width: 130, height: 130)
                .clipShape(Circle())
                .overlay(
                    Circle().stroke(Color.gray, lineWidth: 1)
                )
            } else {
                Circle()
                    .fill(Color.blue)
                    .frame(width: 130, height: 130)
                    .overlay(Text("TED").foregroundColor(.white).bold())
            }
            
            // Center Hole
            Circle()
                .fill(Color.white)
                .frame(width: 10, height: 10)
            
            // Play Button Overlay (when paused)
            if !isPlaying {
                Image(systemName: "play.circle.fill")
                    .resizable()
                    .frame(width: 64, height: 64)
                    .foregroundColor(.white.opacity(0.8))
            }
        }
        .rotationEffect(.degrees(rotationAngle))
        .gesture(
            DragGesture()
                .onChanged { value in
                    // Center of the view (assuming 200x200 frame)
                    let center = CGPoint(x: 100, y: 100)
                    let vector = CGVector(dx: value.location.x - center.x, dy: value.location.y - center.y)
                    let angleInDegrees = atan2(vector.dy, vector.dx) * 180 / .pi
                    
                    if let previous = lastAngle {
                        var delta = angleInDegrees - previous
                        // Handle wrap-around (e.g. 179 -> -179 should be positive delta)
                        if delta > 180 { delta -= 360 }
                        else if delta < -180 { delta += 360 }
                        
                        // Visual update
                        rotationAngle += delta
                        
                        // Seek update (Sensitivity: 1 full rotation = 15 seconds)
                        let timeDelta = delta * (15.0 / 360.0)
                        onSeek(timeDelta)
                    }
                    lastAngle = angleInDegrees
                }
                .onEnded { _ in
                    lastAngle = nil
                }
        )
    }
}
