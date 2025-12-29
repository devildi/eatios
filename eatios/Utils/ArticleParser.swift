//
//  ArticleParser.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import Foundation

class ArticleParser {
    static let shared = ArticleParser()
    
    private init() {}
    
    enum ParseError: Error {
        case invalidURL
        case networkError(Error)
        case noData
        case decodingError
    }
    
    func parse(urlStr: String) async throws -> (title: String, content: String) {
        guard let url = URL(string: urlStr) else {
            throw ParseError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        
        guard let html = String(data: data, encoding: .utf8) else {
            throw ParseError.decodingError
        }
        
        let title = extractTitle(from: html)
        let content = extractContent(from: html)
        
        return (title, content)
    }
    
    private func extractTitle(from html: String) -> String {
        // Strategy 1: og:title
        if let match = regexMatch(in: html, pattern: "<meta property=\"og:title\" content=\"([^\"]+)\"") {
            return match
        }
        // Strategy 2: twitter:title
        if let match = regexMatch(in: html, pattern: "<meta name=\"twitter:title\" content=\"([^\"]+)\"") {
            return match
        }
        // Strategy 3: <title> tag
        if let match = regexMatch(in: html, pattern: "<title>(.*?)</title>") {
            return match
        }
        
        return "Unknown Title"
    }
    
    private func extractContent(from html: String) -> String {
        // WeChat Specific: id="js_content"
        // Since we can't parse DOM, we search for the start and a likely end marker.
        if let rangeStart = html.range(of: "id=\"js_content\"") {
            // We found the ID, but we actully cut INSIDE the tag: <div ... id="js_content" ... >
            // So 'substring' currently starts with attributes. We need to find the closing '>' of this tag.
            var contentStart = rangeStart.upperBound
            
            if let closingTagRange = html.range(of: ">", range: contentStart..<html.endIndex) {
                 contentStart = closingTagRange.upperBound
            }
            
            let substring = html[contentStart...]
            
            // Heuristic ends for WeChat
            let endMarkers = ["class=\"rich_media_tool\"", "var first_sceen__time", "</body>"]
            var rangeEnd: String.Index? = nil
            
            for marker in endMarkers {
                if let end = substring.range(of: marker) {
                    rangeEnd = end.lowerBound
                    break
                }
            }
            
            let contentHtml = String(substring[..<(rangeEnd ?? substring.endIndex)])
            return stripHTMLTags(from: contentHtml).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        // Fallback: Body tag
        if let bodyMatch = regexMatch(in: html, pattern: "<body[^>]*>(.*?)</body>") {
            return stripHTMLTags(from: bodyMatch).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        return "Content extraction failed."
    }
    
    private func regexMatch(in text: String, pattern: String) -> String? {
        do {
            let regex = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
            let nsString = text as NSString
            let results = regex.matches(in: text, options: [], range: NSRange(location: 0, length: nsString.length))
            
            if let first = results.first, first.numberOfRanges > 1 {
                return nsString.substring(with: first.range(at: 1))
            }
        } catch {
            print("Regex error: \(error)")
        }
        return nil
    }
    
    private func stripHTMLTags(from string: String) -> String {
        // 1. Remove scripts and styles first
        var text = string.replacingOccurrences(of: "<script[^>]*>[\\s\\S]*?</script>", with: "", options: .regularExpression, range: nil)
        text = text.replacingOccurrences(of: "<style[^>]*>[\\s\\S]*?</style>", with: "", options: .regularExpression, range: nil)
        
        // 2. Remove tags
        text = text.replacingOccurrences(of: "<[^>]+>", with: "\n", options: .regularExpression, range: nil)
        
        // 3. Decode entities (Basic ones)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
        
        // 4. Collapse whitespace
        text = text.replacingOccurrences(of: "\n\\s*\n", with: "\n\n", options: .regularExpression)
        
        return text
    }
}
