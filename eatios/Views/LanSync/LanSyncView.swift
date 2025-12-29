//
//  LanSyncView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI
import CoreData
import zlib

struct LanSyncView: View {
    @Environment(\.managedObjectContext) private var viewContext
    
    @StateObject private var server = SimpleHTTPServer()
    @State private var mode: SyncMode = .none
    @State private var hostIP = ""
    @State private var syncLog = ""
    @State private var articleCount = 0
    @State private var healthDataCount = 0
    @State private var imageCount = 0
    @State private var isSyncing = false
    @State private var isPreparing = false
    
    enum SyncMode {
        case none, sender, receiver
    }
    
    var body: some View {
        VStack {
            if mode == .none {
                // Mode Selection
                VStack(spacing: 20) {
                    
                    Button(action: {
                        mode = .sender
                        startServer()
                    }) {
                        VStack {
                            if isPreparing {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle())
                                    .scaleEffect(2.0)
                                    .frame(height: 60)
                                Text("正在准备...")
                                    .font(.headline)
                                    .foregroundColor(.gray)
                            } else {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.system(size: 60))
                                Text("发送端")
                                    .font(.headline)
                            }
                        }
                        .frame(width: 200, height: 150)
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(12)
                    }
                    .disabled(isPreparing)
                    
                    Button(action: { mode = .receiver }) {
                        VStack {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 60))
                            Text("接收端")
                                .font(.headline)
                        }
                        .frame(width: 200, height: 150)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(12)
                    }
                }
            } else if mode == .sender {
                // Sender View
                VStack(spacing: 20) {
                    // Pie Chart
                    DataStatsPieChart(
                        articleCount: articleCount,
                        healthDataCount: healthDataCount,
                        imageCount: imageCount
                    )
                    .frame(width: 200, height: 200)
                    
                    if server.isRunning {
                        Text("准备发送")
                            .font(.title)
                            .foregroundColor(.green)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("在接收端输入此 IP：")
                                .foregroundColor(.gray)
                            Text(server.ipAddress)
                                .font(.system(size: 32, weight: .bold)) // Larger IP
                                .padding()
                                .background(Color.gray.opacity(0.2))
                                .cornerRadius(8)
                                .textSelection(.enabled) // Allow copying IP
                        }
                    } else {
                        ProgressView("正在启动服务器...")
                    }
                    
                    Spacer()
                    Button("停止并退出") {
                        server.stop()
                        mode = .none
                    }
                    .foregroundColor(.red)
                    
                    // Simple Debug Log
                    ScrollView {
                        Text(server.lastLog)
                            .font(.caption2)
                            .foregroundColor(.gray)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled) // Allow copying logs
                    }
                    .frame(height: 100)
                    .background(Color.black.opacity(0.05))
                    .cornerRadius(8)
                }
                .padding()
            } else if mode == .receiver {
                // Receiver View
                VStack(spacing: 20) {
                    Text("连接到发送端")
                        .font(.title2)
                    
                    TextField("输入发送端 IP (例如: 192.168.1.5)", text: $hostIP)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .keyboardType(.decimalPad) // Optimize for IP input
                        .padding()
                    
                    Button(action: {
                        downloadData()
                    }) {
                        if isSyncing {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle())
                                .tint(.black) // Ensure it's visible on button
                        } else {
                            Text("立即同步")
                        }
                    }
                    .disabled(isSyncing)
                    .buttonStyle(.borderedProminent)
                    
                    ScrollView {
                        Text(syncLog)
                            .font(.caption)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .textSelection(.enabled) // Allow copying receiver logs
                    }
                    .frame(height: 200)
                    .background(Color.black.opacity(0.05))
                    .cornerRadius(8)
                    
                    Spacer()
                    Button("取消") {
                        if !isSyncing { mode = .none }
                    }
                    .disabled(isSyncing)
                }
                .padding()
            }
        }
        .navigationTitle("局域网同步")
        .onDisappear {
            server.stop()
        }
    }
    
    private func startServer() {
        // Load data counts for pie chart
        loadDataCounts()
        
        isPreparing = true
        
        // 1. Fetch Data on Main Thread
        let syncData = fetchLocalData()
        
        // 2. Heavy processing on Background Type
        DispatchQueue.global(qos: .userInitiated).async { [weak server] in // Capture server weakly? Server is StateObject, better capture self
            if let tempURL = self.generateZipFile(from: syncData) {
                DispatchQueue.main.async {
                    self.server.tempFileURL = tempURL
                    
                    // 3. Provider reads from file
                    self.server.dataProvider = {
                        try? Data(contentsOf: tempURL)
                    }
                    
                    self.server.start()
                    self.isPreparing = false
                }
            } else {
                print("Failed to generate backup file")
                DispatchQueue.main.async {
                    self.isPreparing = false
                }
            }
        }
    }
    
    private func fetchLocalData() -> SyncData {
        let articles = try? viewContext.fetch(NSFetchRequest<Article>(entityName: "Article"))
        let events = try? viewContext.fetch(NSFetchRequest<Event>(entityName: "Event"))
        let healthDataList = try? viewContext.fetch(NSFetchRequest<HealthData>(entityName: "HealthData"))
        
        let syncArticles = articles?.map { SyncData.SyncArticle(id: .string($0.id?.uuidString ?? UUID().uuidString), title: $0.title ?? "", content: $0.content ?? "", url: $0.url ?? "", timestamp: $0.timestamp ?? Date()) } ?? []
        let syncEvents = events?.map { SyncData.SyncEvent(id: .string($0.id?.uuidString ?? UUID().uuidString), type: $0.type ?? "Unknown", timestamp: $0.timestamp ?? Date(), imagePath: $0.imagePath) } ?? []
        let syncHealthData = healthDataList?.map { SyncData.SyncHealthData(id: .string($0.id?.uuidString ?? UUID().uuidString), type: $0.type ?? "Unknown", timestamp: $0.timestamp ?? Date(), value1: $0.value1, value2: $0.value2) } ?? []
        
        return SyncData(articles: syncArticles, events: syncEvents, healthData: syncHealthData)
    }
    
    private func generateZipFile(from syncData: SyncData) -> URL? {
        do {
            // 1. Encode JSON (Use milliseconds for Android compat)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .millisecondsSince1970
            let jsonData = try encoder.encode(syncData)
            
            // 2. Create ZIP
            let zipper = SimpleZipper()
            zipper.addEntry(filename: "data.json", data: jsonData)
            
            // 3. Add Images
            let fileManager = FileManager.default
            let documentsDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
            
            for event in syncData.events {
                if let imagePath = event.imagePath, !imagePath.isEmpty {
                    // Try to finding the file
                    let fileURL = documentsDirectory.appendingPathComponent(imagePath)
                    if fileManager.fileExists(atPath: fileURL.path), let imageData = try? Data(contentsOf: fileURL) {
                        // Android expects images in "images/" folder
                        zipper.addEntry(filename: "images/\(imagePath)", data: imageData)
                    }
                }
            }
            
            let zipBytes = zipper.build()
            
            // 4. Write to Temp File
            let tempDir = FileManager.default.temporaryDirectory
            let tempFile = tempDir.appendingPathComponent("backup_\(UUID().uuidString).zip")
            try zipBytes.write(to: tempFile)
            
            print("Exported ZIP to \(tempFile.path). Size: \(zipBytes.count)")
            return tempFile
            
        } catch {
            print("Export failed: \(error)")
            return nil
        }
    }
    
    private func downloadData() {
        // Construct standard URL from IP
        let cleanIP = hostIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanIP.isEmpty else { return }
        
        let urlString = "http://\(cleanIP):8080/backup.zip"
        
        guard let url = URL(string: urlString) else {
            let msg = "IP 格式无效\n"
            syncLog += msg
            print(msg)
            return
        }
        
        let connectMsg = "正在连接到 \(cleanIP)...\n"
        syncLog += connectMsg
        print(connectMsg)

        isSyncing = true
        
        URLSession.shared.dataTask(with: url) { data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    let errMsg = "错误: \(error.localizedDescription)\n"
                    self.syncLog += errMsg
                    print(errMsg)
                    self.isSyncing = false
                    return
                }
                
                guard let data = data else {
                    let noDataMsg = "未收到数据\n"
                    self.syncLog += noDataMsg
                    print(noDataMsg)
                    self.isSyncing = false
                    return
                }
                
                let mbSize = Double(data.count) / (1024 * 1024)
                let rxMsg = String(format: "接收到 %.2f MB. 正在解压...\n", mbSize)
                self.syncLog += rxMsg
                print(rxMsg)
                
                // Import Logic
                self.importData(data)
                self.isSyncing = false
            }
        }.resume()
    }
    
    private func importData(_ zipData: Data) {
        syncLog += "正在解析 ZIP (目录)...\n"
        print("Parsing ZIP (Central Directory)...")
        
        let files = UnzipHelper.unzip(data: zipData)
        
        if files.isEmpty {
            let err = "解压失败或 ZIP 为空.\n"
            syncLog += err
            print(err)
            return
        }
        
        // Handle data.json
        if let jsonData = files["data.json"] {
            do {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .millisecondsSince1970
                let syncData = try decoder.decode(SyncData.self, from: jsonData)
                self.processSyncData(syncData)
            } catch {
                let jsonErr = "JSON 解析错误: \(error)\n"
                syncLog += jsonErr
                print(jsonErr)
            }
        } else {
            let err = "错误: ZIP 中未找到 data.json.\n"
            syncLog += err
            print(err)
        }
        
        // Handle Images
        for (filename, data) in files {
            if filename.hasSuffix(".jpg") || filename.hasSuffix(".png") {
                 let cleanFilename = URL(fileURLWithPath: filename).lastPathComponent
                 saveImage(filename: cleanFilename, data: data)
            }
        }
    }
    
    private func saveImage(filename: String, data: Data) {
        let fileManager = FileManager.default
        let documentsDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileURL = documentsDirectory.appendingPathComponent(filename)
        try? data.write(to: fileURL)
    }
    
    private func processSyncData(_ syncData: SyncData) {
        let foundMsg = "发现 \(syncData.articles.count) 篇文章, \(syncData.events.count) 个事件, \(syncData.healthData.count) 条健康记录.\n"
        syncLog += foundMsg
        print(foundMsg)
        
        viewContext.perform {
            // Deduplication Check
            // 1. Clear Existing Data
            let entities = ["Article", "Event", "HealthData"]
            for entityName in entities {
                let fetchRequest = NSFetchRequest<NSManagedObject>(entityName: entityName)
                if let objects = try? viewContext.fetch(fetchRequest) {
                    for object in objects {
                        viewContext.delete(object)
                    }
                }
            }
            // Force save to clear old data effectively
            try? viewContext.save()
            
            // 2. Import New Data
            for item in syncData.articles {
                let obj = Article(context: self.viewContext)
                obj.id = item.id.uuid
                obj.title = item.title
                obj.content = item.content
                obj.url = item.url
                obj.timestamp = item.timestamp
            }
            
            for item in syncData.events {
                let obj = Event(context: self.viewContext)
                obj.id = item.id.uuid
                obj.type = item.type
                obj.timestamp = item.timestamp
                // Clean path: Android might send "images/foo.jpg", we saved as "foo.jpg"
                if let path = item.imagePath {
                    obj.imagePath = URL(fileURLWithPath: path).lastPathComponent
                } else {
                    obj.imagePath = nil
                }
            }
            
            for item in syncData.healthData {
                let obj = HealthData(context: self.viewContext)
                obj.id = item.id.uuid
                // Use robust matching logic
                let rawType = item.type.trimmingCharacters(in: .whitespacesAndNewlines)
                // Use robust matching logic
                
                let lowerType = rawType.lowercased()
                
                // Fuzzy match for "weight"
                if lowerType.contains("weight") {
                    obj.type = "Weight"
                    // User confirmed data is already in Jin
                    obj.value1 = item.value1
                } else if lowerType.contains("bloodpressure") || lowerType.contains("blood_pressure") {
                    obj.type = "BloodPressure"
                    obj.value1 = item.value1
                } else {
                    obj.type = rawType
                    obj.value1 = item.value1
                }
                
                obj.timestamp = item.timestamp
                // obj.value1 is set above based on type conversion
                obj.value2 = item.value2 ?? 0.0
            }
            
            try? viewContext.save()
            
            let weightCount = syncData.healthData.filter { $0.type == "Weight" }.count
            let bpCount = syncData.healthData.filter { $0.type == "BloodPressure" }.count
            
            let successMsg = "导入成功! 体重数据: \(weightCount), 血压数据: \(bpCount)\n"
            syncLog += successMsg
            print(successMsg)
        }
    }
    
    private func loadDataCounts() {
        // Fetch counts
        let articleFetch = NSFetchRequest<Article>(entityName: "Article")
        let healthDataFetch = NSFetchRequest<HealthData>(entityName: "HealthData")
        let eventFetch = NSFetchRequest<Event>(entityName: "Event")
        
        articleCount = (try? viewContext.count(for: articleFetch)) ?? 0
        healthDataCount = (try? viewContext.count(for: healthDataFetch)) ?? 0
        
        // Count events with images
        let events = (try? viewContext.fetch(eventFetch)) ?? []
        imageCount = events.filter { $0.imagePath != nil && !($0.imagePath?.isEmpty ?? true) }.count
    }
}

struct DataStatsPieChart: View {
    let articleCount: Int
    let healthDataCount: Int
    let imageCount: Int
    
    private var total: Int {
        articleCount + healthDataCount + imageCount
    }
    
    private var slices: [(color: Color, percentage: Double, label: String, count: Int)] {
        guard total > 0 else { return [] }
        return [
            (Color.blue, Double(articleCount) / Double(total), "文章", articleCount),
            (Color.green, Double(healthDataCount) / Double(total), "身体数据", healthDataCount),
            (Color.orange, Double(imageCount) / Double(total), "图片", imageCount)
        ].filter { $0.percentage > 0 }
    }
    
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                if total == 0 {
                    Circle()
                        .fill(Color.gray.opacity(0.2))
                    Text("暂无数据")
                        .foregroundColor(.gray)
                } else {
                    ForEach(Array(slices.enumerated()), id: \.offset) { index, slice in
                        PieSlice(
                            startAngle: startAngle(for: index),
                            endAngle: endAngle(for: index),
                            color: slice.color
                        )
                    }
                }
            }
            .frame(width: 160, height: 160)
            
            // Legend
            if total > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(slices.enumerated()), id: \.offset) { _, slice in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(slice.color)
                                .frame(width: 12, height: 12)
                            Text("\(slice.label): \(slice.count)")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                }
            }
        }
    }
    
    private func startAngle(for index: Int) -> Angle {
        let previousPercentages = slices.prefix(index).reduce(0.0) { $0 + $1.percentage }
        return Angle(degrees: previousPercentages * 360 - 90)
    }
    
    private func endAngle(for index: Int) -> Angle {
        let previousPercentages = slices.prefix(index + 1).reduce(0.0) { $0 + $1.percentage }
        return Angle(degrees: previousPercentages * 360 - 90)
    }
}

struct PieSlice: View {
    let startAngle: Angle
    let endAngle: Angle
    let color: Color
    
    var body: some View {
        GeometryReader { geometry in
            Path { path in
                let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
                let radius = min(geometry.size.width, geometry.size.height) / 2
                
                path.move(to: center)
                path.addArc(
                    center: center,
                    radius: radius,
                    startAngle: startAngle,
                    endAngle: endAngle,
                    clockwise: false
                )
                path.closeSubpath()
            }
            .fill(color)
        }
    }
}

/// A very simple, "Store-only" (no compression) ZIP writer.
/// This allows creating ZIP files natively in Swift without external dependencies (libz, etc.)
/// sufficient for wrapping data.json and images for transfer.
class SimpleZipper {
    
    struct ZipEntry {
        let filename: String
        let data: Data
    }
    
    private var entries: [ZipEntry] = []
    
    func addEntry(filename: String, data: Data) {
        entries.append(ZipEntry(filename: filename, data: data))
    }
    
    func build() -> Data {
        var zipData = Data()
        var centralDirectory = Data()
        var offset = 0
        
        for entry in entries {
            let filenameData = entry.filename.data(using: .utf8) ?? Data()
            let contentData = entry.data
            let crc = calculateCRC32(data: contentData)
            
            // Local File Header Signature (0x04034b50)
            zipData.append(contentsOf: [0x50, 0x4b, 0x03, 0x04])
            // Version needed to extract (2.0)
            zipData.append(contentsOf: [0x14, 0x00])
            // General purpose bit flag
            zipData.append(contentsOf: [0x00, 0x00])
            // Compression method (0 = Store)
            zipData.append(contentsOf: [0x00, 0x00])
            // Last mod file time & date (Placeholder 0)
            zipData.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
            // CRC-32
            zipData.append(uint32ToData(crc))
            // Compressed size
            zipData.append(uint32ToData(UInt32(contentData.count)))
            // Uncompressed size
            zipData.append(uint32ToData(UInt32(contentData.count)))
            // Filename length
            zipData.append(uint16ToData(UInt16(filenameData.count)))
            // Extra field length
            zipData.append(contentsOf: [0x00, 0x00])
            // Filename
            zipData.append(filenameData)
            // Content
            zipData.append(contentData)
            
            // Central Directory File Header
            // Signature (0x02014b50)
            centralDirectory.append(contentsOf: [0x50, 0x4b, 0x01, 0x02])
            // Version made by
            centralDirectory.append(contentsOf: [0x14, 0x00])
            // Version needed to extract
            centralDirectory.append(contentsOf: [0x14, 0x00])
            // General purpose bit flag
            centralDirectory.append(contentsOf: [0x00, 0x00])
            // Compression method (0 = Store)
            centralDirectory.append(contentsOf: [0x00, 0x00])
            // Last mod file time & date
            centralDirectory.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
            // CRC-32
            centralDirectory.append(uint32ToData(crc))
            // Compressed size
            centralDirectory.append(uint32ToData(UInt32(contentData.count)))
            // Uncompressed size
            centralDirectory.append(uint32ToData(UInt32(contentData.count)))
            // Filename length
            centralDirectory.append(uint16ToData(UInt16(filenameData.count)))
            // Extra field length
            centralDirectory.append(contentsOf: [0x00, 0x00])
            // File comment length
            centralDirectory.append(contentsOf: [0x00, 0x00])
            // Disk number start
            centralDirectory.append(contentsOf: [0x00, 0x00])
            // Internal file attributes
            centralDirectory.append(contentsOf: [0x00, 0x00])
            // External file attributes
            centralDirectory.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
            // Relative offset of local header
            centralDirectory.append(uint32ToData(UInt32(offset)))
            // Filename
            centralDirectory.append(filenameData)
            
            // Advance offset
            // Header size (30 bytes) + filename + content
            offset += 30 + filenameData.count + contentData.count
        }
        
        let cdOffset = zipData.count
        zipData.append(centralDirectory)
        
        // End of central directory record
        // Signature (0x06054b50)
        zipData.append(contentsOf: [0x50, 0x4b, 0x05, 0x06])
        // Number of this disk
        zipData.append(contentsOf: [0x00, 0x00])
        // Disk where central directory starts
        zipData.append(contentsOf: [0x00, 0x00])
        // Number of central directory records on this disk
        zipData.append(uint16ToData(UInt16(entries.count)))
        // Total number of central directory records
        zipData.append(uint16ToData(UInt16(entries.count)))
        // Size of central directory
        zipData.append(uint32ToData(UInt32(centralDirectory.count)))
        // Offset of start of central directory
        zipData.append(uint32ToData(UInt32(cdOffset)))
        // ZIP file comment length
        zipData.append(contentsOf: [0x00, 0x00])
        
        return zipData
    }
    
    private func uint16ToData(_ value: UInt16) -> Data {
        var val = value.littleEndian
        return Data(bytes: &val, count: MemoryLayout<UInt16>.size)
    }
    
    private func uint32ToData(_ value: UInt32) -> Data {
        var val = value.littleEndian
        return Data(bytes: &val, count: MemoryLayout<UInt32>.size)
    }
    
    // Simple CRC32 implementation using zlib if available, or a swift lookup table
    // Since we want 0 dependencies, let's use a basic Swift implementation or imported zlib
    private func calculateCRC32(data: Data) -> UInt32 {
        // Precomputed CRC table
        let table: [UInt32] = [
            0x00000000, 0x77073096, 0xee0e612c, 0x990951ba, 0x076dc419, 0x706af48f, 0xe963a535, 0x9e6495a3,
            0x0edb8832, 0x79dcb8a4, 0xe0d5e91e, 0x97d2d988, 0x09b64c2b, 0x7eb17cbd, 0xe7b82d07, 0x90bf1d91,
            0x1db71064, 0x6ab020f2, 0xf3b97148, 0x84be41de, 0x1adad47d, 0x6ddde4eb, 0xf4d4b551, 0x83d385c7,
            0x136c9856, 0x646ba8c0, 0xfd62f97a, 0x8a65c9ec, 0x14015c4f, 0x63066cd9, 0xfa0f3d63, 0x8d080df5,
            0x3b6e20c8, 0x4c69105e, 0xd56041e4, 0xa2677172, 0x3c03e4d1, 0x4b04d447, 0xd20d85fd, 0xa50ab56b,
            0x35b5a8fa, 0x42b2986c, 0xdbbbc9d6, 0xacbcf940, 0x32d86ce3, 0x45df5c75, 0xdcd60dcf, 0xabd13d59,
            0x26d930ac, 0x51de003a, 0xc8d75180, 0xbfd06116, 0x21b4f4b5, 0x56b3c423, 0xcfba9599, 0xb8bda50f,
            0x2802b89e, 0x5f058808, 0xc60cd9b2, 0xb10be924, 0x2f6f7c87, 0x58684c11, 0xc1611dab, 0xb6662d3d,
            0x76dc4190, 0x01db7106, 0x98d220bc, 0xefd5102a, 0x71b18589, 0x06b6b51f, 0x9fbfe4a5, 0xe8b8d433,
            0x7807c9a2, 0x0f00f934, 0x9609a88e, 0xe10e9818, 0x7f6a0dbb, 0x086d3d2d, 0x91646c97, 0xe6635c01,
            0x6b6b51f4, 0x1c6c6162, 0x856530d8, 0xf262004e, 0x6c0695ed, 0x1b01a57b, 0x8208f4c1, 0xf50fc457,
            0x65b0d9c6, 0x12b7e950, 0x8bbeb8ea, 0xfcb9887c, 0x62dd1ddf, 0x15da2d49, 0x8cd37cf3, 0xfbd44c65,
            0x4db26158, 0x3ab551ce, 0xa3bc0074, 0xd4bb30e2, 0x4adfa541, 0x3dd895d7, 0xa4d1c46d, 0xd3d6f4fb,
            0x4369e96a, 0x346ed9fc, 0xad678846, 0xda60b8d0, 0x44042d73, 0x33031de5, 0xaa0a4c5f, 0xdd0d7cc9,
            0x5005713c, 0x270241aa, 0xbe0b1010, 0xc90c2086, 0x5768b525, 0x206f85b3, 0xb966d409, 0xce61e49f,
            0x5edef90e, 0x29d9c998, 0xb0d09822, 0xc7d7a8b4, 0x59b33d17, 0x2eb40d81, 0xb7bd5c3b, 0xc0ba6cad,
            0xedb88320, 0x9abfb3b6, 0x03b6e20c, 0x74b1d29a, 0xead54739, 0x9dd277af, 0x04db2615, 0x73dc1683,
            0xe3630b12, 0x94643b84, 0x0d6d6a3e, 0x7a6a5aa8, 0xe40ecf0b, 0x9309ff9d, 0x0a00ae27, 0x7d079eb1,
            0xf00f9344, 0x8708a3d2, 0x1e01f268, 0x6906c2fe, 0xf762575d, 0x806567cb, 0x196c3671, 0x6e6b06e7,
            0xfed41b76, 0x89d32be0, 0x10da7a5a, 0x67dd4acc, 0xf9b9df6f, 0x8ebeeff9, 0x17b7be43, 0x60b08ed5,
            0xd6d6a3e8, 0xa1d1937e, 0x38d8c2c4, 0x4fdff252, 0xd1bb67f1, 0xa6bc5767, 0x3fb506dd, 0x48b2364b,
            0xd80d2bda, 0xaf0a1b4c, 0x36034af6, 0x41047a60, 0xdf60efc3, 0xa867df55, 0x316e8eef, 0x4669be79,
            0xcb61b38c, 0xbc66831a, 0x256fd2a0, 0x5268e236, 0xcc0c7795, 0xbb0b4703, 0x220216b9, 0x5505262f,
            0xc5ba3bbe, 0xb2bd0b28, 0x2bb45a92, 0x5cb36a04, 0xc2d7ffa7, 0xb5d0cf31, 0x2cd99e8b, 0x5bdeae1d,
            0x9b64c2b0, 0xec63f226, 0x756aa39c, 0x026d930a, 0x9c0906a9, 0xeb0e363f, 0x72076785, 0x05005713,
            0x95bf4a82, 0xe2b87a14, 0x7bb12bae, 0x0cb61b38, 0x92d28e9b, 0xe5d5be0d, 0x7cdcefb7, 0x0bdbdf21,
            0x86d3d2d4, 0xf1d4e242, 0x68ddb3f8, 0x1fda836e, 0x81be16cd, 0xf6b9265b, 0x6fb077e1, 0x18b74777,
            0x88085ae6, 0xff0f6a70, 0x66063bca, 0x11010b5c, 0x8f659eff, 0xf862ae69, 0x616bffd3, 0x166ccf45,
            0xa00ae278, 0xd70dd2ee, 0x4e048354, 0x3903b3c2, 0xa7672661, 0xd06016f7, 0x4969474d, 0x3e6e77db,
            0xaed16a4a, 0xd9d65adc, 0x40df0b66, 0x37d83bf0, 0xa9bcae53, 0xdebb9ec5, 0x47b2cf7f, 0x30b5ffe9,
            0xbdbdf21c, 0xcabac28a, 0x53b39330, 0x24b4a3a6, 0xbad03605, 0xcdd70693, 0x54de5729, 0x23d967bf,
            0xb3667a2e, 0xc4614ab8, 0x5d681b02, 0x2a6f2b94, 0xb40bbe37, 0xc30c8ea1, 0x5a05df1b, 0x2d02ef8d
        ]
        
        var crc: UInt32 = 0xFFFFFFFF
        data.forEach { byte in
            let index = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = (crc >> 8) ^ table[index]
        }
        return crc ^ 0xFFFFFFFF
    }
}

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
            if lhOffset + 30 > data.count { break } // Sanity check
            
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
            if inflateInit2_(&stream, -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) != Z_OK {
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
                    
                    let ret = inflate(&stream, Z_NO_FLUSH)
                    
                    let wrote = chunkSize - Int(stream.avail_out)
                    if wrote > 0 {
                        decompressedData.append(bufferPtr.baseAddress!, count: wrote)
                    }
                    
                    if ret == Z_STREAM_END {
                        // Done
                    } else if ret != Z_OK && ret != Z_BUF_ERROR {
                        // Error (Z_BUF_ERROR is fine if we just need more output space)
                    }
                }
                
                if stream.avail_out != 0 { break } // All output produced?
            }
             
            return decompressedData
        }
    }
}
