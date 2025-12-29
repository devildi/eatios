import SwiftUI
import CoreData

struct BloodPressureTrendView: View {
    @Environment(\.managedObjectContext) private var viewContext
    
    // Fetch BP data (type="BloodPressure"), sorted by date
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \HealthData.timestamp, ascending: true)],
        predicate: NSPredicate(format: "type == %@", "BloodPressure"),
        animation: .default)
    private var allBPData: FetchedResults<HealthData>
    
    @State private var selectedData: HealthData?
    @State private var displayDate = Date()
    
    var body: some View {
        VStack {
            if currentMonthData.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "heart.text.square")
                        .font(.system(size: 48))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("本月暂无血压数据")
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 30)
                        .onEnded { value in
                            handleSwipe(translation: value.translation)
                        }
                )
            } else {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let height = geometry.size.height
                    
                    // Define chart area with margins for labels (Top: 30, Left: 40, Right: 10, Bottom: 10)
                    let chartFrame = CGRect(x: 40, y: 30, width: width - 50, height: height - 40)
                    
                    let xRange = 70.0...150.0 // Requested BPRange
                    let daysInMonth = rangeOfDaysInMonth()
                    
                    ZStack {
                        // 1. Grid & Labels
                        Canvas { context, size in
                            // Draw Vertical Grid Lines (BP Value)
                            for v in stride(from: 70, through: 150, by: 10) {
                                let x = chartFrame.minX + (Double(v) - xRange.lowerBound) / (xRange.upperBound - xRange.lowerBound) * chartFrame.width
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
                                let text = Text("\(v)").font(.caption2).foregroundColor(.gray)
                                context.draw(text, at: CGPoint(x: x, y: chartFrame.minY - 8), anchor: .bottom)
                            }
                            
                            // Draw Horizontal Grid Lines (Date)
                            let dayStep = max(1, daysInMonth.count / 10)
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
                        
                        // 2. Data Lines & Points
                        Canvas { context, size in
                            // Path for Low BP (Green) - value2
                            var lowPath = Path()
                            var lowPoints: [CGPoint] = []
                            
                            // Path for High BP (Red) - value1
                            var highPath = Path()
                            var highPoints: [CGPoint] = []
                            
                            for item in currentMonthData {
                                if let date = item.timestamp {
                                    let day = Calendar.current.component(.day, from: date)
                                    // Y Position based on day
                                    let y = chartFrame.minY + (Double(day - 1) / Double(daysInMonth.count - 1)) * chartFrame.height
                                    
                                    // Low BP Point
                                    let lowVal = item.value2
                                    let clampedLow = min(max(lowVal, xRange.lowerBound), xRange.upperBound)
                                    let lowX = chartFrame.minX + (clampedLow - xRange.lowerBound) / (xRange.upperBound - xRange.lowerBound) * chartFrame.width
                                    let lowPoint = CGPoint(x: lowX, y: y)
                                    lowPoints.append(lowPoint)
                                    
                                    if lowPath.isEmpty { lowPath.move(to: lowPoint) } else { lowPath.addLine(to: lowPoint) }
                                    
                                    // High BP Point
                                    let highVal = item.value1
                                    let clampedHigh = min(max(highVal, xRange.lowerBound), xRange.upperBound)
                                    let highX = chartFrame.minX + (clampedHigh - xRange.lowerBound) / (xRange.upperBound - xRange.lowerBound) * chartFrame.width
                                    let highPoint = CGPoint(x: highX, y: y)
                                    highPoints.append(highPoint)
                                    
                                    if highPath.isEmpty { highPath.move(to: highPoint) } else { highPath.addLine(to: highPoint) }
                                }
                            }
                            
                            // Stroke Paths
                            context.stroke(lowPath, with: .color(.green), lineWidth: 2)
                            context.stroke(highPath, with: .color(.red), lineWidth: 2)
                            
                            // Draw Points
                            for p in lowPoints {
                                let rect = CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)
                                context.fill(Path(ellipseIn: rect), with: .color(.green))
                                context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1)
                            }
                            for p in highPoints {
                                let rect = CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)
                                context.fill(Path(ellipseIn: rect), with: .color(.red))
                                context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1)
                            }
                        }
                        
                        // 3. Selection Indicator
                        if let selected = selectedData, let date = selected.timestamp {
                            let day = Calendar.current.component(.day, from: date)
                            let y = chartFrame.minY + (Double(day - 1) / Double(daysInMonth.count - 1)) * chartFrame.height
                            
                            // We position the tooltip centrally based on Y, since there are two X points
                            let centerX = chartFrame.midX
                            
                            Circle()
                                .fill(Color.gray)
                                .frame(width: 8, height: 8)
                                .position(x: centerX, y: y) // Just a marker on the timeline
                                .opacity(0) // Invisible anchor
                                .overlay(
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(date.formatted(.dateTime.month().day()))
                                            .font(.caption2)
                                            .foregroundColor(.white.opacity(0.8))
                                        HStack {
                                            Text("高压: \(Int(selected.value1))")
                                                .font(.caption.bold())
                                                .foregroundColor(.red)
                                            Text("低压: \(Int(selected.value2))")
                                                .font(.caption.bold())
                                                .foregroundColor(.green)
                                        }
                                    }
                                    .padding(8)
                                    .background(Color.black.opacity(0.8))
                                    .cornerRadius(8)
                                    .offset(y: -50)
                                    .position(x: centerX, y: y)
                                )
                        }
                    }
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
                                    let approximateDay = Int(((y - chartFrame.minY) / chartFrame.height) * Double(totalDays - 1)) + 1
                                    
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
                                handleSwipe(translation: value.translation)
                            }
                    )
                }
            }
        }
        .navigationTitle("\(currentMonth)月血压走势")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private func handleSwipe(translation: CGSize) {
        let horizontalAmount = translation.width
        let verticalAmount = translation.height
        
        if abs(horizontalAmount) > abs(verticalAmount) && abs(horizontalAmount) > 50 {
            if horizontalAmount < 0 {
                changeMonth(by: 1)
            } else {
                changeMonth(by: -1)
            }
        }
    }
    
    private func changeMonth(by value: Int) {
        if let newDate = Calendar.current.date(byAdding: .month, value: value, to: displayDate) {
            displayDate = newDate
            selectedData = nil
        }
    }
    
    private var currentMonthData: [HealthData] {
        let calendar = Calendar.current
        return allBPData.filter {
            guard let date = $0.timestamp else { return false }
            return calendar.isDate(date, equalTo: displayDate, toGranularity: .month)
        }
    }
    
    private func rangeOfDaysInMonth() -> Range<Int> {
        let calendar = Calendar.current
        let range = calendar.range(of: .day, in: .month, for: displayDate)!
        return range
    }
    
    private var currentMonth: Int {
        Calendar.current.component(.month, from: displayDate)
    }
}
