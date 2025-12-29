import Foundation
import zlib

// Helper for Unzipping (Parsing Central Directory + Inflate)
class UnzipHelper {
    static func unzip(data: Data) -> [String: Data] {
        var results: [String: Data] = [:]
        
        // 1. Find End of Central Directory (EOCD)
        // Scan backwards from end for signature 0x06054b50
        guard let eocdOffset = findEOCD(data: data) else {
            print("EOCD not found")
            return [:]
        }
        
        // 2. Read EOCD
        // Offset 10: Total Entries (2 bytes)
        // Offset 12: Size of CD (4 bytes)
        // Offset 16: Offset of CD (4 bytes)
        
        let cdOffset = getUInt32(data: data, offset: eocdOffset + 16)
        let totalEntries = getUInt16(data: data, offset: eocdOffset + 10)
        
        // 3. Iterate Central Directory
        var currentOffset = Int(cdOffset)
        
        for _ in 0..<totalEntries {
            if currentOffset >= data.count { break }
            
            // CD Signature 0x02014b50
            if data[currentOffset] != 0x50 || data[currentOffset+1] != 0x4b { break }
            
            // Offset 10: Compression Method (2 bytes)
            let method = getUInt16(data: data, offset: currentOffset + 10)
            
            // Offset 20: Compressed Size (4 bytes)
            let compressedSize = getUInt32(data: data, offset: currentOffset + 20)
            
            // Offset 24: Uncompressed Size (4 bytes)
            // let uncompressedSize = getUInt32(data: data, offset: currentOffset + 24)
            
            // Offset 28: Filename Length (2 bytes)
            let filenameLen = getUInt16(data: data, offset: currentOffset + 28)
            
            // Offset 30: Extra Field Length (2 bytes)
            let extraLen = getUInt16(data: data, offset: currentOffset + 30)
            
            // Offset 32: Comment Length (2 bytes)
            let commentLen = getUInt16(data: data, offset: currentOffset + 32)
            
            // Offset 42: Relative Offset of Local Header (4 bytes)
            let localHeaderOffset = getUInt32(data: data, offset: currentOffset + 42)
            
            // Filename (Offset 46)
            let nameData = data.subdata(in: (currentOffset + 46)..<(currentOffset + 46 + Int(filenameLen)))
            let filename = String(data: nameData, encoding: .utf8) ?? "unknown"
            
            // Extract Content
            // Jump to Local Header to skip variable length Local Extra Fields (which might differ from CD)
            // Local Header: 30 bytes + Name + Extra.
            // We need to read Local Header to get Local Extra Field Length because it might differ from CD Extra Field.
            
            let lhOffset = Int(localHeaderOffset)
            // Local Filename Len at lhOffset+26
            let lhNameLen = getUInt16(data: data, offset: lhOffset + 26)
            // Local Extra Len at lhOffset+28
            let lhExtraLen = getUInt16(data: data, offset: lhOffset + 28)
            
            let dataStart = lhOffset + 30 + Int(lhNameLen) + Int(lhExtraLen)
            
            if dataStart + Int(compressedSize) <= data.count {
                let compressedData = data.subdata(in: dataStart..<(dataStart + Int(compressedSize)))
                
                var finalData: Data?
                
                if method == 0 {
                    // Stored
                    finalData = compressedData
                } else if method == 8 {
                    // Deflated
                    finalData = inflateData(compressedData)
                }
                
                if let fd = finalData {
                    results[filename] = fd
                }
            }
            
            // Move to next CD entry
            currentOffset += 46 + Int(filenameLen) + Int(extraLen) + Int(commentLen)
        }
        
        return results
    }
    
    private static func findEOCD(data: Data) -> Int? {
        let maxSearch = min(data.count, 65535 + 22)
        var pos = data.count - 22
        while pos >= data.count - maxSearch {
             if pos >= 0 && data[pos] == 0x50 && data[pos+1] == 0x4b && data[pos+2] == 0x05 && data[pos+3] == 0x06 {
                 return pos
             }
             pos -= 1
        }
        return nil
    }
    
    private static func getUInt16(data: Data, offset: Int) -> UInt16 {
        return UInt16(data[offset]) | (UInt16(data[offset+1]) << 8)
    }
    
    private static func getUInt32(data: Data, offset: Int) -> UInt32 {
        return UInt32(data[offset]) | (UInt32(data[offset+1]) << 8) | (UInt32(data[offset+2]) << 16) | (UInt32(data[offset+3]) << 24)
    }
    
    private static func inflateData(_ data: Data) -> Data? {
        // Raw Inflate using zlib
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Data? in
            var stream = z_stream()
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: bytes.bindMemory(to: Bytef.self).baseAddress)
            stream.avail_in = uInt(data.count)
            
            // -MAX_WBITS for raw deflate (no zlib header)
            if inflateInit2_(&stream, -15, "1.2.11", Int32(MemoryLayout<z_stream>.size)) != Z_OK {
                return nil
            }
            
            var decompressedData = Data()
            let chunkSize = 16384
            var buffer = [UInt8](repeating: 0, count: chunkSize)
            
            defer { inflateEnd(&stream) }
            
            while true {
                buffer.withUnsafeMutableBufferPointer { bufferPtr in
                    stream.next_out = bufferPtr.baseAddress
                    stream.avail_out = uInt(chunkSize)
                    
                    let ret = zlib.inflate(&stream, Z_NO_FLUSH)
                    
                    let wrote = chunkSize - Int(stream.avail_out)
                    if wrote > 0 {
                        decompressedData.append(bufferPtr.baseAddress!, count: wrote)
                    }
                    
                    if ret == Z_STREAM_END {
                        // Done
                    } else if ret != Z_OK {
                        // Error
                        print("Inflate error: \(ret)")
                    }
                }
                
                if stream.avail_out != 0 { break } // All output produced?
            }
             
            return decompressedData
        }
    }
}
