//
//  TedRSSParser.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import Foundation

struct TedEpisode: Identifiable, Codable {
    let id: UUID
    let title: String
    let audioURL: URL
    let imageURL: URL?
    let link: URL?
    let description: String?
    let duration: String?
    
    // Explicit init for decoding if needed, or default memberwise
    init(id: UUID = UUID(), title: String, audioURL: URL, imageURL: URL?, link: URL?, description: String?, duration: String?) {
        self.id = id
        self.title = title
        self.audioURL = audioURL
        self.imageURL = imageURL
        self.link = link
        self.description = description
        self.duration = duration
    }
    
    var durationInSeconds: Double {
        guard let duration = duration else { return 0 }
        let parts = duration.components(separatedBy: ":").reversed().compactMap { Double($0) }
        var seconds: Double = 0
        for (index, part) in parts.enumerated() {
            seconds += part * pow(60, Double(index))
        }
        return seconds
    }
}

class TedRSSParser {
    
    func fetchLatestEpisode() async throws -> TedEpisode? {
        guard let url = URL(string: "https://feeds.feedburner.com/tedtalks_audio") else {
            return nil
        }
        
        let (data, _) = try await URLSession.shared.data(from: url)
        
        return await Task.detached {
            let delegate = RSSParserDelegate()
            let parser = XMLParser(data: data)
            parser.delegate = delegate
            parser.parse()
            return delegate.episodes.first
        }.value
    }
    
    func fetchTranscript(for episode: TedEpisode) async throws -> [TranscriptCue] {
        guard let link = episode.link else { return [] }
        
        // 1. Follow Redirect to get real URL
        var request = URLRequest(url: link)
        request.httpMethod = "HEAD"
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              let realURL = httpResponse.url else { return [] }
        
        // 2. Append /transcript and fetch HTML
        let transcriptURL = realURL.appendingPathComponent("transcript")
        var htmlRequest = URLRequest(url: transcriptURL)
        htmlRequest.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        
        let (htmlData, _) = try await URLSession.shared.data(for: htmlRequest)
        guard let html = String(data: htmlData, encoding: .utf8) else { return [] }
        
        // 3. Extract JSON
        guard let jsonString = extractNextData(from: html),
              let jsonData = jsonString.data(using: .utf8) else { return [] }
        
        // 4. Decode
        let decoder = JSONDecoder()
        let nextData = try decoder.decode(NextData.self, from: jsonData)
        
        guard let paragraphs = nextData.props.pageProps.transcriptData?.translation?.paragraphs,
              let videoDuration = nextData.props.pageProps.videoData?.duration else { return [] }
        
        // 5. Calculate Offset
        let rssDuration = episode.durationInSeconds
        let offset = max(0, rssDuration - Double(videoDuration))
        
        // 6. Flatten and Adjust Time
        var transcripts: [TranscriptCue] = []
        for paragraph in paragraphs {
            guard let cues = paragraph.cues else { continue }
            for cue in cues {
                // Time is in ms, convert to seconds and add offset
                let startTime = (Double(cue.time) / 1000.0) + offset
                transcripts.append(TranscriptCue(time: startTime, text: cue.text))
            }
        }
        
        return transcripts
    }
    
    private func extractNextData(from html: String) -> String? {
        let pattern = "<script id=\"__NEXT_DATA__\" type=\"application/json\">(.*?)</script>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let nsString = html as NSString
        let results = regex.matches(in: html, options: [], range: NSRange(location: 0, length: nsString.length))
        
        if let match = results.first, match.numberOfRanges > 1 {
            return nsString.substring(with: match.range(at: 1))
        }
        return nil
    }
}

private class RSSParserDelegate: NSObject, XMLParserDelegate {
    var episodes: [TedEpisode] = []
    
    private var currentElement = ""
    private var currentTitle: String = ""
    private var currentImageURL: String = ""
    private var currentEnclosureURL: String = ""
    private var currentLink: String = ""
    private var currentDescription: String = ""
    private var currentDuration: String = ""
    private var insideItem = false
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        
        if elementName == "item" {
            insideItem = true
            currentTitle = ""
            currentImageURL = ""
            currentEnclosureURL = ""
            currentLink = ""
            currentDescription = ""
            currentDuration = ""
        }
        
        if insideItem {
            if elementName == "enclosure" {
                if let url = attributeDict["url"] {
                    currentEnclosureURL = url
                }
            } else if elementName == "itunes:image" {
                if let href = attributeDict["href"] {
                    currentImageURL = href
                }
            }
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if insideItem {
            if currentElement == "title" {
                currentTitle += string
            } else if currentElement == "description" {
                currentDescription += string
            } else if currentElement == "link" {
                currentLink += string
            } else if currentElement == "itunes:duration" {
                currentDuration += string
            }
        }
    }
    
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if insideItem {
            if let string = String(data: CDATABlock, encoding: .utf8) {
                if currentElement == "title" {
                    currentTitle += string
                } else if currentElement == "description" {
                    currentDescription += string
                }
            }
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "item" {
            insideItem = false
            
            if !currentTitle.isEmpty, let url = URL(string: currentEnclosureURL) {
                let imageURL = URL(string: currentImageURL)
                let linkURL = URL(string: currentLink.trimmingCharacters(in: .whitespacesAndNewlines))
                
                // Strip HTML from description
                let cleanDescription = currentDescription.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression, range: nil).trimmingCharacters(in: .whitespacesAndNewlines)
                
                let episode = TedEpisode(title: currentTitle.trimmingCharacters(in: .whitespacesAndNewlines), audioURL: url, imageURL: imageURL, link: linkURL, description: cleanDescription, duration: currentDuration)
                episodes.append(episode)
            }
        }
    }
}
