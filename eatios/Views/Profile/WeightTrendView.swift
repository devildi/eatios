import SwiftUI
import CoreData

struct WeightTrendView: View {
    @Environment(\.managedObjectContext) private var viewContext
    
    // Fetch only Weight data, sorted by date
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \HealthData.timestamp, ascending: true)],
        predicate: NSPredicate(format: "type == %@", "Weight"),
        animation: .default)
    private var allWeights: FetchedResults<HealthData>
    
    @State private var selectedData: HealthData?
    @State private var dragPosition: CGPoint?
    @State private var displayDate = Date()
    
    var body: some View {
        VStack {
            if currentMonthData.isEmpty {
                emptyStateView
            } else {
                GeometryReader { geometry in
                    chartContent(width: geometry.size.width, height: geometry.size.height)
                }
            }
        }
        .navigationTitle("\(currentMonth)月体重走势")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    // MARK: - Subviews
    
    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 48))
                .foregroundColor(.gray.opacity(0.5))
            Text("本月暂无体重数据")
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle()) // Ensure gesture works even on empty area
        .gesture(
            DragGesture(minimumDistance: 30) // Minimum distance for swipe
                .onEnded { value in
                    handleSwipe(translation: value.translation)
                }
        )
    }
    
    private func chartContent(width: CGFloat, height: CGFloat) -> some View {
        // Define chart area with margins for labels (Top: 30, Left: 40, Right: 10, Bottom: 10)
        let chartFrame = CGRect(x: 40, y: 30, width: width - 50, height: height - 40)
        
        let dataValues = currentMonthData.map { $0.value1 }
        let rawMin = dataValues.min() ?? 120.0
        let rawMax = dataValues.max() ?? 160.0
        
        let minVal = floor(rawMin / 10.0) * 10.0
        let calculatedMax = ceil(rawMax / 10.0) * 10.0
        // Ensure at least 10 unit range
        let maxVal = max(calculatedMax, minVal + 10.0)
        
        let xRange = minVal...maxVal
        let daysInMonth = rangeOfDaysInMonth()
        
        return ZStack {
            // 1. Grid & Labels
            Canvas { context, size in
                // Draw Vertical Grid Lines (Weight)
                let rangeSpan = xRange.upperBound - xRange.lowerBound
                // Aim for about 5 grid lines
                let step = max(1.0, rangeSpan / 5.0)
                
                for w in stride(from: xRange.lowerBound, through: xRange.upperBound, by: step) {
                    let x = chartFrame.minX + (Double(w) - xRange.lowerBound) / (xRange.upperBound - xRange.lowerBound) * chartFrame.width
                    
                    let path = Path { p in
                        p.move(to: CGPoint(x: x, y: chartFrame.minY))
                        p.addLine(to: CGPoint(x: x, y: chartFrame.maxY))
                    }
                    context.stroke(path, with: .color(.gray.opacity(0.2)), lineWidth: 1)
                    
                    // Tick Mark (Top)
                    let tickPath = Path { p in
                        p.move(to: CGPoint(x: x, y: chartFrame.minY))
                        p.addLine(to: CGPoint(x: x, y: chartFrame.minY - 5))
                    }
                    context.stroke(tickPath, with: .color(.gray), lineWidth: 1)
                    
                    // Label
                    let text = Text("\(String(format: "%.1f", w))").font(.caption2).foregroundColor(.gray)
                    context.draw(text, at: CGPoint(x: x, y: chartFrame.minY - 8), anchor: .bottom)
                }
                
                // Draw Horizontal Grid Lines (Date)
                let dayStep = max(1, daysInMonth.count / 10) // Limit labels
                for day in stride(from: 1, through: daysInMonth.count, by: dayStep) {
                    let y = chartFrame.minY + (Double(day - 1) / Double(daysInMonth.count - 1)) * chartFrame.height
                    
                    let path = Path { p in
                        p.move(to: CGPoint(x: chartFrame.minX, y: y))
                        p.addLine(to: CGPoint(x: chartFrame.maxX, y: y))
                    }
                    context.stroke(path, with: .color(.gray.opacity(0.2)), lineWidth: 1)
                    
                    // Tick Mark (Left)
                    let tickPath = Path { p in
                        p.move(to: CGPoint(x: chartFrame.minX, y: y))
                        p.addLine(to: CGPoint(x: chartFrame.minX - 5, y: y))
                    }
                    context.stroke(tickPath, with: .color(.gray), lineWidth: 1)
                    
                    // Label
                    let text = Text("\(day)日").font(.caption2).foregroundColor(.gray)
                    context.draw(text, at: CGPoint(x: chartFrame.minX - 8, y: y), anchor: .trailing)
                }
            }
            
            // 2. Data Line & Points
            Canvas { context, size in
                var path = Path()
                var points: [CGPoint] = []
                
                for item in currentMonthData {
                    if let date = item.timestamp {
                        let day = Calendar.current.component(.day, from: date)
                        let weight = item.value1
                        
                        let x = chartFrame.minX + (weight - xRange.lowerBound) / (xRange.upperBound - xRange.lowerBound) * chartFrame.width
                        let y = chartFrame.minY + (Double(day - 1) / Double(daysInMonth.count - 1)) * chartFrame.height
                        
                        let point = CGPoint(x: x, y: y)
                        points.append(point)
                        
                        if path.isEmpty {
                            path.move(to: point)
                        } else {
                            path.addLine(to: point)
                        }
                    }
                }
                
                context.stroke(path, with: .color(.blue), lineWidth: 2)
                
                for point in points {
                    let rect = CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)
                    context.fill(Path(ellipseIn: rect), with: .color(.blue))
                    context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1)
                }
            }
            
            // 3. Selection Indicator
            if let selected = selectedData, let date = selected.timestamp {
                let day = Calendar.current.component(.day, from: date)
                let weight = selected.value1
                let x = chartFrame.minX + (weight - xRange.lowerBound) / (xRange.upperBound - xRange.lowerBound) * chartFrame.width
                let y = chartFrame.minY + (Double(day - 1) / Double(daysInMonth.count - 1)) * chartFrame.height
                
                Circle()
                    .fill(Color.blue)
                    .frame(width: 12, height: 12)
                    .position(x: x, y: y)
                    .overlay(
                        VStack(spacing: 4) {
                            Text(date.formatted(.dateTime.month().day()))
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.8))
                            Text("体重: \(weight, specifier: "%.1f")斤")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                        }
                        .padding(8)
                        .background(Color.black.opacity(0.8))
                        .cornerRadius(8)
                        .offset(y: -50) // Match BP offset
                        .position(x: x, y: y)
                    )
            }
        }
        // 4. Interaction Layer
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    // Logic:
                    // 1. If translation is small (Tap/Press), we select.
                    // 2. If translation is large, we only select if it is Vertical (Scrubbing).
                    // 3. If translation is large and Horizontal, it's a Swipe (handled in onEnded), so we ignore here.
                    
                    let isTapOrPress = abs(value.translation.width) < 10 && abs(value.translation.height) < 10
                    let isVerticalDrag = abs(value.translation.height) > abs(value.translation.width)
                    
                    if isTapOrPress || isVerticalDrag {
                         let y = value.location.y
                         let totalDays = daysInMonth.count
                         // Reverse map Y to Day
                         let approximateDay = Int(((y - chartFrame.minY) / chartFrame.height) * Double(totalDays - 1)) + 1
                         
                         // Find nearest data point to this day
                         if let match = currentMonthData.min(by: {
                             let day1 = Calendar.current.component(.day, from: $0.timestamp ?? Date())
                             let day2 = Calendar.current.component(.day, from: $1.timestamp ?? Date())
                             return abs(day1 - approximateDay) < abs(day2 - approximateDay)
                         }) {
                             selectedData = match
                         }
                    }
                }
                .onEnded { value in
                    // Check for Swipe Priority
                    handleSwipe(translation: value.translation)
                    // Optional: Reset selection if needed, but keeping it is fine
                }
        )
    }
    
    // MARK: - Logic
    
    private func handleSwipe(translation: CGSize) {
        let horizontalAmount = translation.width
        let verticalAmount = translation.height
        
        // Threshold for swipe (e.g. 50pts)
        if abs(horizontalAmount) > abs(verticalAmount) && abs(horizontalAmount) > 50 {
            if horizontalAmount < 0 {
                // Left Swipe -> Next Month
                changeMonth(by: 1)
            } else {
                // Right Swipe -> Previous Month
                changeMonth(by: -1)
            }
        }
    }
    
    private func changeMonth(by value: Int) {
        if let newDate = Calendar.current.date(byAdding: .month, value: value, to: displayDate) {
            displayDate = newDate
            selectedData = nil // Reset selection when changing month
        }
    }
    
    // Filter data to show only current month
    private var currentMonthData: [HealthData] {
        let calendar = Calendar.current
        return allWeights.filter {
            guard let date = $0.timestamp else { return false }
            return calendar.isDate(date, equalTo: displayDate, toGranularity: .month)
        }
    }
    
    private func rangeOfDaysInMonth() -> Range<Int> {
        let calendar = Calendar.current
        let range = calendar.range(of: .day, in: .month, for: displayDate)!
        return range
    }
    
    // Get current month as Int (1-12)
    private var currentMonth: Int {
        Calendar.current.component(.month, from: displayDate)
    }
}
