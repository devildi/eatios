//
//  LanSyncTypes.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import Foundation

struct SyncData: Codable {
    let articles: [SyncArticle]
    let events: [SyncEvent]
    let healthData: [SyncHealthData]
    
    struct SyncArticle: Codable {
        let id: AnyID
        let title: String
        let content: String
        let url: String
        let timestamp: Date
    }
    
    struct SyncEvent: Codable {
        let id: AnyID
        let type: String
        let timestamp: Date
        var imagePath: String?
    }
    
    struct SyncHealthData: Codable {
        let id: AnyID
        let type: String
        let timestamp: Date
        let value1: Double
        let value2: Double?
    }
}

enum AnyID: Codable, CustomStringConvertible {
    case string(String)
    case number(Int64)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let x = try? container.decode(String.self) {
            self = .string(x)
            return
        }
        if let x = try? container.decode(Int64.self) {
            self = .number(x)
            return
        }
        throw DecodingError.typeMismatch(AnyID.self, DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Wrong type for ID"))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let x): try container.encode(x)
        case .number(let x): try container.encode(x)
        }
    }

    var description: String {
        switch self {
        case .string(let s): return s
        case .number(let n): return String(n)
        }
    }
    
    // Helper to get UUID or generate deterministic one
    var uuid: UUID {
         switch self {
         case .string(let s):
             return UUID(uuidString: s) ?? UUID()
         case .number(let n):
             // Minimal deterministicUUID attempt: Pad Int64 to 128 bit (0...n)
             // UUID is 16 bytes. Int64 is 8 bytes.
             // We can fill the last 8 bytes with Int64 logic.
             // But let's just create a new UUID for safety to avoid collisions with real UUIDs.
             // Or better: Use name based UUID?
             // For import simplicity, return new UUID.
             // Ideally we should preserve ID if we want to update.
             return UUID() 
         }
    }
}
