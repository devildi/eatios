//
//  ProfileView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI
import CoreData

struct ProfileView: View {
    @Environment(\.managedObjectContext) private var viewContext
    
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Event.timestamp, ascending: true)],
        animation: .default)
    private var allEvents: FetchedResults<Event>
    
    @State private var selectedDate = Date()
    @State private var showingAddHealthData = false
    @State private var showingDatePicker = false
    @State private var selectedEvents: [Event]?
    // Layout State
    @State private var timelineSegments: [TimelineSegment] = []

    
    var body: some View {
        NavigationView {
            ZStack {
                // Background
                Color.white.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Timeline Canvas
                    GeometryReader { geo in
                        if todaysEvents.isEmpty {
                            // Empty Day State
                            VStack(spacing: 16) {
                                Image(systemName: "calendar.badge.exclamationmark")
                                    .font(.system(size: 60))
                                    .foregroundColor(.gray.opacity(0.3))
                                Text("无数据")
                                    .font(.title2)
                                    .foregroundColor(.gray.opacity(0.5))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            ScrollView {
                                ZStack(alignment: .topLeading) {
                                    // 1. Draw Timeline (Segments)
                                    TimelineBackground(segments: timelineSegments)
                                        .frame(height: totalHeight + 40) // Add buffer for bottom label 
                                    
                                    // 2. Place Events (Grouped)
                                    ForEach(groupEvents(todaysEvents)) { cluster in
                                        EventTimelineItem(cluster: cluster)
                                            .position(
                                                x: xPosition(for: cluster, in: geo.size.width),
                                                y: yPosition(for: cluster.latestDate)
                                            )
                                            .onTapGesture {
                                                selectedEvents = cluster.events
                                            }
                                    }
                                }
                            }
                        }
                    }
                    .gesture(
                        DragGesture()
                            .onEnded { value in
                                let threshold: CGFloat = 50
                                if value.translation.width < -threshold {
                                    // Swipe Left -> Next Day
                                    changeDate(by: 1)
                                } else if value.translation.width > threshold {
                                    // Swipe Right -> Previous Day
                                    changeDate(by: -1)
                                }
                            }
                    )
                }
                
                // FAB
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                    Button(action: { showingAddHealthData = true }) {
                            Image(systemName: "plus")
                                .font(.system(size: 24, weight: .bold)) // Adjust icon size
                                .foregroundColor(.white)
                                .frame(width: 56, height: 56) // Standard FAB size
                                .background(Color.blue)
                                .clipShape(Circle())
                                .shadow(radius: 4)
                        }
                        .padding()
                    }
                }
                
                // Event Detail Popup
                if let events = selectedEvents, !events.isEmpty {
                    EventDetailPopup(events: events) {
                        selectedEvents = nil
                    } onDelete: { eventToDelete in
                        deleteEvent(eventToDelete)
                        // Update selection list or close if empty
                        if let index = selectedEvents?.firstIndex(of: eventToDelete) {
                            selectedEvents?.remove(at: index)
                        }
                        if selectedEvents?.isEmpty == true {
                            selectedEvents = nil
                        }
                    }
                    .zIndex(2)
                }
            }
            .navigationTitle("吃了什么")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { showingDatePicker = true }) {
                        HStack {
                            Image(systemName: "calendar")
                            Text(dateFormatter.string(from: selectedDate))
                                .font(.caption)
                        }
                    }
                    .foregroundColor(.black)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack {
                        NavigationLink(destination: WeightTrendView()) {
                            Text("体重")
                        }
                        NavigationLink(destination: BloodPressureTrendView()) {
                            Text("血压")
                        }
                        NavigationLink(destination: LanSyncView()) {
                            Image(systemName: "gear")
                        }
                    }
                    .foregroundColor(.black)
                }
            }
            .sheet(isPresented: $showingAddHealthData) {
                AddHealthDataView()
            }
            .sheet(isPresented: $showingDatePicker) {
                let binding = Binding(
                    get: { self.selectedDate },
                    set: {
                        self.selectedDate = $0
                        self.showingDatePicker = false
                    }
                )
                DatePicker("Select Date", selection: binding, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical)
            }
        }
        .onAppear {
            recalculateLayout()
        }
        .onChange(of: selectedDate) { _ in
            recalculateLayout()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSManagedObjectContext.didSaveObjectsNotification)) { _ in
             recalculateLayout()
        }
    }
    
    var todaysEvents: [Event] {
        let calendar = Calendar.current
        return allEvents.filter {
            guard let date = $0.timestamp else { return false }
            return calendar.isDate(date, inSameDayAs: selectedDate)
        }
    }
    
    func changeDate(by days: Int) {
        if let newDate = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) {
            selectedDate = newDate
        }
    }
    
    // MARK: - Non-Linear Layout Logic
    
    struct TimelineSegment {
        let startTime: Double // Hours (0.0 - 24.0)
        let endTime: Double   // Hours
        let isBusy: Bool
        let startY: CGFloat
        let height: CGFloat
        
        var endY: CGFloat { startY + height }
    }
    
    private func recalculateLayout() {
        let events = todaysEvents
        self.timelineSegments = calculateSegments(for: events)
    }


    
    private var totalHeight: CGFloat {
        timelineSegments.last?.endY ?? (30.0 * 24 + 100) // Fallback + extra padding for 24:00
    }
    
    // MARK: - Clustering
    struct EventCluster: Identifiable {
        let id = UUID()
        let events: [Event]
        
        var type: String? { events.first?.type }
        var latestDate: Date? { events.last?.timestamp }
        var earliestDate: Date? { events.first?.timestamp }
    }
    
    private func groupEvents(_ events: [Event]) -> [EventCluster] {
        guard !events.isEmpty else { return [] }
        var clusters: [EventCluster] = []
        var currentBatch: [Event] = []
        
        // Ensure sorted
        let sorted = events.sorted { ($0.timestamp ?? Date.distantPast) < ($1.timestamp ?? Date.distantPast) }
        
        for event in sorted {
            if currentBatch.isEmpty {
                currentBatch.append(event)
                continue
            }
            
            let last = currentBatch.last!
            let t1 = last.timestamp ?? Date.distantPast
            let t2 = event.timestamp ?? Date.distantPast
            
            // Check Type match
            let type1 = (last.type == "MainMeal" || last.type == "Main Meal" || last.type == "正餐") ? "Meal" : "Snack"
            let type2 = (event.type == "MainMeal" || event.type == "Main Meal" || event.type == "正餐") ? "Meal" : "Snack"
            
            // Group if same type AND within 10 mins (600s)
            if type1 == type2 && t2.timeIntervalSince(t1) < 600 {
                currentBatch.append(event)
            } else {
                // Seal previous batch
                clusters.append(EventCluster(events: currentBatch))
                currentBatch = [event]
            }
        }
        
        // Append final batch
        if !currentBatch.isEmpty {
            clusters.append(EventCluster(events: currentBatch))
        }
        
        return clusters
    }

    private func calculateSegments(for events: [Event]) -> [TimelineSegment] {
        // ... (Keep existing implementation) ...
        let calendar = Calendar.current
        var busySlots: Set<Int> = [] 
        
        for event in events {
            guard let date = event.timestamp else { continue }
            let hour = calendar.component(.hour, from: date)
            let minute = calendar.component(.minute, from: date)
            let slotIndex = hour * 2 + (minute >= 30 ? 1 : 0)
            busySlots.insert(slotIndex)
        }
        
        var segments: [TimelineSegment] = []
        var currentY: CGFloat = 30.0 
        
        var i = 0
        while i < 48 {
            let isBusy = busySlots.contains(i)
            let startIndex = i
            while i < 48 && busySlots.contains(i) == isBusy { i += 1 }
            let endIndex = i
            
            let startHour = Double(startIndex) / 2.0
            let endHour = Double(endIndex) / 2.0
            
            let segmentHeight: CGFloat
            if isBusy {
                 segmentHeight = CGFloat(endIndex - startIndex) * 200.0
            } else {
                segmentHeight = 60.0
            }
            
            segments.append(TimelineSegment(
                startTime: startHour,
                endTime: endHour,
                isBusy: isBusy,
                startY: currentY,
                height: segmentHeight
            ))
            currentY += segmentHeight
        }
        return segments
    }
    
    // ... (Keep yPosition) ...
    func yPosition(for date: Date?) -> CGFloat {
        guard let date = date else { return 0 }
        let calendar = Calendar.current
        let hour = Double(calendar.component(.hour, from: date))
        let minute = Double(calendar.component(.minute, from: date))
        let time = hour + minute / 60.0
        
        guard let segment = timelineSegments.first(where: { time >= $0.startTime && time < $0.endTime }) else {
            return timelineSegments.last?.endY ?? 0
        }
        
        let segmentDuration = segment.endTime - segment.startTime
        let progress = (time - segment.startTime) / segmentDuration
        return segment.startY + segment.height * CGFloat(progress)
    }
    
    // Updated xPosition to take Cluster (simplified, no recursion needed)
    func xPosition(for cluster: EventCluster, in width: CGFloat) -> CGFloat {
        let center = width / 2
        let offset: CGFloat = 130 
        
        let type = cluster.type ?? ""
        if type == "正餐" || type == "MainMeal" || type == "Main Meal" {
            return center - offset
        } else {
            return center + offset
        }
    }
    
    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d" 
        return formatter
    }
    
    private func deleteEvent(_ event: Event) {
        viewContext.delete(event)
        do {
            try viewContext.save()
        } catch {
            print("Error deleting event: \(error)")
        }
    }
}

// ... (TimelineBackground unchanged) ...
struct TimelineBackground: View {
    var segments: [ProfileView.TimelineSegment]
    
    var body: some View {
        Canvas { context, size in
            for segment in segments {
                let startY = segment.startY
                let startTime = formatTime(hours: segment.startTime)
                
                // Always draw the segment start tick (boundary)
                drawTick(context: context, size: size, y: startY, text: startTime, isMain: true)
                
                // Only draw intermediate ticks for busy segments
                if segment.isBusy {
                    // Iterate every 10 minutes (10/60 = 0.1666 hours) within the segment
                    let step = 10.0 / 60.0
                    var time = segment.startTime + step
                    
                    // Allow slight epsilon for float comparison to avoid drawing on exactly the end time
                    while time < segment.endTime - 0.001 {
                        let progress = (time - segment.startTime) / (segment.endTime - segment.startTime)
                        let y = segment.startY + segment.height * CGFloat(progress)
                        let label = formatTime(hours: time)
                        
                        drawTick(context: context, size: size, y: y, text: label, isMain: false)
                        
                        time += step
                    }
                }
            }
            
            // Always draw 24:00 (end of last segment)
            if let last = segments.last {
                drawTick(context: context, size: size, y: last.endY, text: formatTime(hours: last.endTime), isMain: true)
            }
        }
    }
    
    private func drawTick(context: GraphicsContext, size: CGSize, y: CGFloat, text: String, isMain: Bool) {
        // Draw Text Left
        var textLeft = Text(text).font(.caption)
        if !isMain { textLeft = textLeft.font(.caption2).foregroundColor(.gray.opacity(0.8)) }
        else { textLeft = textLeft.foregroundColor(.gray) }
        
        context.draw(textLeft, at: CGPoint(x: 30, y: y))
        
        // Draw Text Right
        var textRight = Text(text).font(.caption)
        if !isMain { textRight = textRight.font(.caption2).foregroundColor(.gray.opacity(0.8)) }
        else { textRight = textRight.foregroundColor(.gray) }
        
        context.draw(textRight, at: CGPoint(x: size.width - 30, y: y))
        
        // Draw Line
        let path = Path { p in
            p.move(to: CGPoint(x: 60, y: y))
            p.addLine(to: CGPoint(x: size.width - 60, y: y))
        }
        
        if isMain {
            context.stroke(path, with: .color(.gray.opacity(0.3)), lineWidth: 1)
        } else {
            // Lighter line for intermediate ticks
            context.stroke(path, with: .color(.gray.opacity(0.15)), lineWidth: 1)
        }
    }
    
    private func formatTime(hours: Double) -> String {
        let totalMinutes = Int(round(hours * 60))
        let h = totalMinutes / 60
        let m = totalMinutes % 60
        return String(format: "%d:%02d", h, m)
    }
}

struct EventTimelineItem: View {
    let cluster: ProfileView.EventCluster
    
    // Helper to get type from first event
    private var displayType: String {
        let raw = cluster.type
        if raw == "MainMeal" || raw == "Main Meal" { return "正餐" }
        if raw == "Snack" { return "小吃" }
        return raw ?? "Event"
    }
    
    var body: some View {
        let isSnack = displayType == "小吃"
        let representativeEvent = cluster.events.last // Use latest for timestamp
        
        if isSnack {
            // Right Side: Text Left, Icons Right
            HStack(spacing: 8) {
                VStack(alignment: .trailing) {
                    Text(displayType)
                        .font(.caption)
                        .bold()
                    Text(representativeEvent?.timestamp ?? Date(), style: .time)
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
                
                // Overlapping Icons
                HStack(spacing: -15) {
                    ForEach(cluster.events) { event in
                        if let imagePath = event.imagePath, !imagePath.isEmpty {
                            ThumbnailView(filename: imagePath)
                        } else {
                            Image(systemName: "fork.knife.circle.fill")
                                .resizable()
                                .frame(width: 40, height: 40)
                                .foregroundColor(.green)
                                .background(Circle().fill(Color.white))
                        }
                    }
                }
            }
            .padding(8)
            .background(Color.green.opacity(0.1))
            .cornerRadius(20) // Pill shape
        } else {
            // Left Side: Icons Left, Text Right
            HStack(spacing: 8) {
                // Overlapping Icons
                HStack(spacing: -15) {
                    ForEach(cluster.events) { event in
                        if let imagePath = event.imagePath, !imagePath.isEmpty {
                            ThumbnailView(filename: imagePath)
                        } else {
                            Image(systemName: "fork.knife.circle.fill")
                                .resizable()
                                .frame(width: 40, height: 40)
                                .foregroundColor(.blue)
                                .background(Circle().fill(Color.white))
                        }
                    }
                }
                
                VStack(alignment: .leading) {
                    Text(displayType)
                        .font(.caption)
                        .bold()
                    Text(representativeEvent?.timestamp ?? Date(), style: .time)
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
            }
            .padding(8)
            .background(Color.blue.opacity(0.1))
            .cornerRadius(20)
        }
    }
}

// Moved from AddHealthDataView.swift to fix scope visibility
struct AddHealthDataView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) private var dismiss
    
    @State private var highBP: String = ""
    @State private var lowBP: String = ""
    @State private var weight: String = ""
    
    @State private var showingAlert = false
    @State private var alertMessage = ""
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("血压 (mmHg)")) {
                    TextField("高压 (收缩压)", text: $highBP)
                        .keyboardType(.numberPad)
                    TextField("低压 (舒张压)", text: $lowBP)
                        .keyboardType(.numberPad)
                }
                
                Section(header: Text("体重")) {
                    TextField("请输入斤数", text: $weight)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("输入身体数据")
            .navigationBarItems(
                leading: Button("取消") {
                    dismiss()
                },
                trailing: Button("保存") {
                    saveData()
                }
            )
            .alert("提示", isPresented: $showingAlert) {
                Button("确定", role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
        }
    }
    
    private func saveData() {
        // Validate BP
        let hasHigh = !highBP.isEmpty
        let hasLow = !lowBP.isEmpty
        
        if (hasHigh && !hasLow) || (!hasHigh && hasLow) {
            alertMessage = "血压必须成对输入"
            showingAlert = true
            return
        }
        
        var savedAny = false
        let timestamp = Date()
        
        // Save BP
        if let high = Double(highBP), let low = Double(lowBP) {
            let bpData = HealthData(context: viewContext)
            bpData.id = UUID()
            bpData.type = "BloodPressure"
            bpData.timestamp = timestamp
            bpData.value1 = high
            bpData.value2 = low
            savedAny = true
        }
        
        // Save Weight
        if let w = Double(weight) {
            let wData = HealthData(context: viewContext)
            wData.id = UUID()
            wData.type = "Weight"
            wData.timestamp = timestamp
            wData.value1 = w
            wData.value2 = 0 // Not used for weight
            savedAny = true
        }
        
        if savedAny {
            do {
                try viewContext.save()
                dismiss()
            } catch {
                alertMessage = "保存失败: \(error.localizedDescription)"
                showingAlert = true
            }
        } else {
            // Nothing to save is technically fine, just dismiss or warn?
            // Let's warn if empty
            if highBP.isEmpty && lowBP.isEmpty && weight.isEmpty {
                 dismiss()
            } else {
                alertMessage = "请输入有效的数值"
                showingAlert = true
            }
        }
    }
}
// MARK: - Image Optimization
class ThumbnailCache {
    static let shared = NSCache<NSString, UIImage>()
    
    // Config limit if needed
    private init() {
        ThumbnailCache.shared.countLimit = 100 // Cache last 100 thumbnails
    }
}

struct ThumbnailView: View {
    let filename: String
    
    @State private var image: UIImage?
    @State private var isLoading = true
    
    var body: some View {
        Group {
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                // Placeholder
                ZStack {
                    Color.gray.opacity(0.1)
                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.5)
                    } else {
                        Image(systemName: "photo")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(Circle())
        .background(Circle().fill(Color.white))
        .onAppear {
            loadThumbnail()
        }
    }
    
    private func loadThumbnail() {
        // 1. Check Cache
        let cacheKey = filename as NSString
        if let cached = ThumbnailCache.shared.object(forKey: cacheKey) {
            self.image = cached
            self.isLoading = false
            return
        }
        
        // 2. Load Async
        DispatchQueue.global(qos: .userInitiated).async {
            let fileManager = FileManager.default
            let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let fileURL = documents.appendingPathComponent(filename)
            
            // Check file existence
            guard fileManager.fileExists(atPath: fileURL.path) else {
                DispatchQueue.main.async {
                    self.isLoading = false
                }
                return
            }
            
            // Downsample Logic
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: 120 // 3x for 40pt
            ]
            
            guard let imageSource = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
                  let cgImage = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary)
            else {
                DispatchQueue.main.async { self.isLoading = false }
                return
            }
            
            let uiImage = UIImage(cgImage: cgImage)
            
            // 3. Cache & Update UI
            ThumbnailCache.shared.setObject(uiImage, forKey: cacheKey)
            
            DispatchQueue.main.async {
                self.image = uiImage
                self.isLoading = false
            }
        }
    }
}
