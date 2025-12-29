
import Foundation

// Root structure for __NEXT_DATA__
struct NextData: Codable {
    let props: NextDataProps
}

struct NextDataProps: Codable {
    let pageProps: PageProps
}

struct PageProps: Codable {
    let transcriptData: TranscriptData?
    let videoData: VideoData?
}

struct VideoData: Codable {
    let duration: Int? // Video duration in seconds
}

struct TranscriptData: Codable {
    let translation: Translation?
}

struct Translation: Codable {
    let paragraphs: [Paragraph]?
}

struct Paragraph: Codable {
    let cues: [Cue]?
}

struct Cue: Codable {
    let time: Int // Start time in milliseconds
    let text: String
}

// Flat model for UI
struct TranscriptCue: Identifiable, Codable {
    let id: UUID
    let time: Double // Seconds
    let text: String
    
    init(id: UUID = UUID(), time: Double, text: String) {
        self.id = id
        self.time = time
        self.text = text
    }
}
