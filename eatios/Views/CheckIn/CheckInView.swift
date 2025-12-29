//
//  CheckInView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/28.
//

import SwiftUI

struct CheckInView: View {
    @State private var currentDate = Date()
    @State private var selectedDate: Date? // Track selected date
    
    // Override States
    @State private var customWorkdays: Set<Date> = []
    @State private var customRestDays: Set<Date> = []
    @State private var alertDate: Date?
    @State private var showingAlert = false
    
    // Countdown State
    @State private var checkInCountdown = 0
    @State private var isCheckInDisabled = false
    
    private let calendar = Calendar.current
    
    // Grid columns
    private let columns = Array(repeating: GridItem(.flexible()), count: 7)
    private let weekDays = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
    
    var body: some View {
        NavigationView {
             ZStack(alignment: .bottomTrailing) {
                 VStack(spacing: 0) {
                     // Calendar Header (Weekdays)
                     HStack {
                         ForEach(weekDays, id: \.self) { day in
                             Text(day)
                                 .font(.caption)
                                 .fontWeight(.bold)
                                 .foregroundColor(.gray)
                                 .frame(maxWidth: .infinity)
                         }
                     }
                     .padding(.vertical, 10)
                     .background(Color.white)
                     
                     // Calendar Grid
                     LazyVGrid(columns: columns, spacing: 15) {
                         // Empty placeholders for offset
                         ForEach(0..<firstDayOffset, id: \.self) { _ in
                             Text("")
                                 .frame(maxWidth: .infinity)
                         }
                         
                         // Days
                         ForEach(daysInMonth, id: \.self) { date in
                             // Normalizing date for Set storage
                             let normalizedDate = calendar.startOfDay(for: date)
                             
                             Text(dayString(from: date))
                                 .font(.system(size: 16))
                                 .frame(width: 40, height: 40) // Square shape
                                 .background(
                                     isRestDay(normalizedDate) ? Color.clear : Color.gray.opacity(0.1)
                                 )
                                 .overlay(
                                     Group {
                                         // Today indicator (bottom line)
                                         if isToday(date) {
                                             Rectangle()
                                                 .fill(Color.blue)
                                                 .frame(height: 3)
                                                 .frame(maxHeight: .infinity, alignment: .bottom)
                                         }
                                         
                                         // Selection indicator (border)
                                         if isSelected(date) && !isToday(date) {
                                             RoundedRectangle(cornerRadius: 8)
                                                 .stroke(Color.blue, lineWidth: 3)
                                         }
                                     }
                                 )
                                 .foregroundColor(isToday(date) ? .blue : .primary)
                                 .cornerRadius(8) // Rounded corners for square
                                 .onTapGesture {
                                     selectedDate = date
                                 }
                                 .onLongPressGesture {
                                     alertDate = normalizedDate
                                     showingAlert = true
                                 }
                         }
                     }
                     .padding(.vertical, 10)
                     
                     // Statistics View
                     VStack(alignment: .leading, spacing: 10) {
                         let totalLogged: Double = 140.0
                         let todayLogged: Double = 0.0
                         
                         let x = Double(daysInMonth.filter { !isRestDay($0) }.count)
                         let y = x * 7.5
                         
                         // Z: Workdays passed (including today)
                         let z = Double(daysInMonth.filter { date in
                             !isRestDay(date) && calendar.compare(date, to: Date(), toGranularity: .day) != .orderedDescending
                         }.count)
                         
                         let m = totalLogged - (z * 7.5)
                         let n = y - totalLogged
                         
                         // Line 1
                         Text("共有\(Int(x))个工作日，总工时\(String(format: "%.1f", y))小时")
                             .font(.system(size: 14, weight: .bold))
                         
                         // Line 2
                         HStack(spacing: 0) {
                             Text("本月已打卡：\(Int(z)) x 7.5 \(m >= 0 ? "+" : "-") ")
                             Text(String(format: "%.1f", abs(m)))
                                 .foregroundColor(m >= 0 ? .green : .red)
                             Text(" = \(String(format: "%.1f", totalLogged))小时")
                         }
                         .font(.system(size: 14))
                         
                         // Line 3
                         Text("还需打卡：\(String(format: "%.1f", n))小时")
                             .font(.system(size: 14))
                         
                         // Line 4
                         Text("今日已打卡：\(String(format: "%.1f", todayLogged))小时")
                             .font(.system(size: 14))
                     }
                     .frame(maxWidth: .infinity, alignment: .leading)
                     .padding()
                     .background(Color.gray.opacity(0.1))
                     .cornerRadius(8)
                     
                     Spacer()
                 }
                 .padding(.horizontal)
                 
                 // FAB
                 Button(action: {
                     startCheckInCountdown()
                 }) {
                     Text(isCheckInDisabled ? "上班 (\(checkInCountdown)s)" : "上班")
                         .font(.system(size: 16, weight: .bold))
                         .foregroundColor(.white)
                         .frame(width: 100, height: 50)
                         .background(isCheckInDisabled ? Color.gray : Color.blue)
                         .cornerRadius(25)
                         .shadow(radius: 4)
                 }
                 .padding()
                 .padding(.bottom, 20) // Adjust for tab bar if needed
                 .disabled(isCheckInDisabled)
             }
             .navigationTitle("打卡")
             .navigationBarTitleDisplayMode(.inline)
             .toolbar {
                 ToolbarItem(placement: .navigationBarLeading) {
                     Text(todayDateString)
                         .font(.system(.body, design: .monospaced)) 
                 }
                 ToolbarItem(placement: .navigationBarTrailing) {
                     Button(action: {
                         // Action placeholder
                     }) {
                         Text("校正工时")
                             .font(.system(size: 14, weight: .bold))
                             .foregroundColor(.white)
                             .padding(.horizontal, 12)
                             .padding(.vertical, 6)
                             .background(Color.blue) // Match navigation bar blue
                             .cornerRadius(10) // Rounded corners
                     }
                 }
             }
             .alert(isPresented: $showingAlert) {
                 guard let date = alertDate else { return Alert(title: Text("Error")) }
                 let isCurrentlyRest = isRestDay(date)
                 let title = isCurrentlyRest ? "是否更改为工作日？" : "是否更改为休息日？"
                 
                 return Alert(
                     title: Text(title),
                     primaryButton: .default(Text("确认")) {
                         toggleDayStatus(date)
                     },
                     secondaryButton: .cancel(Text("取消"))
                 )
             }
             .onAppear {
                 loadOverrides()
             }
        }
    }
    
    private var todayDateString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter.string(from: Date())
    }
    
    // MARK: - Calendar Helpers
    
    private var daysInMonth: [Date] {
        guard let range = calendar.range(of: .day, in: .month, for: currentDate),
              let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: currentDate))
        else { return [] }
        
        return range.compactMap { day -> Date? in
            return calendar.date(byAdding: .day, value: day - 1, to: monthStart)
        }
    }
    
    /// Offset for the first day of the month (0 = Mon, 6 = Sun)
    /// Standard Gregorian components.weekday returns 1=Sun, 2=Mon...
    /// We want to start on Mon.
    private var firstDayOffset: Int {
        guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: currentDate)) else { return 0 }
        let weekday = calendar.component(.weekday, from: monthStart)
        // Convert to 0=Mon ... 6=Sun
        // Sunday(1) -> 6
        // Monday(2) -> 0
        // ...
        // Saturday(7) -> 5
        let offset = (weekday + 5) % 7
        return offset
    }
    
    private func dayString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }
    
    private func isToday(_ date: Date) -> Bool {
        return calendar.isDateInToday(date)
    }
    
    private func isWeekend(_ date: Date) -> Bool {
        let weekday = calendar.component(.weekday, from: date)
        return weekday == 1 || weekday == 7 // 1=Sun, 7=Sat
    }
    
    private func isRestDay(_ date: Date) -> Bool {
        // Check overrides first
        if customWorkdays.contains(date) { return false }
        if customRestDays.contains(date) { return true }
        
        // Default to weekend check
        return isWeekend(date)
    }
    
    private func toggleDayStatus(_ date: Date) {
        if isRestDay(date) {
            // Change from Rest -> Work
            customRestDays.remove(date)
            // If it's naturally a weekend, mark as custom workday
            if isWeekend(date) {
                customWorkdays.insert(date)
            }
        } else {
            // Change from Work -> Rest
            customWorkdays.remove(date)
            // If it's naturally a workday, mark as custom rest day
            if !isWeekend(date) {
                customRestDays.insert(date)
            }
        }
        saveOverrides()
    }
    
    private func isSelected(_ date: Date) -> Bool {
        guard let selectedDate = selectedDate else { return false }
        return calendar.isDate(date, inSameDayAs: selectedDate)
    }
    
    private func startCheckInCountdown() {
        checkInCountdown = 10
        isCheckInDisabled = true
        
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            if checkInCountdown > 0 {
                checkInCountdown -= 1
            } else {
                timer.invalidate()
                isCheckInDisabled = false
            }
        }
    }
    
    // MARK: - Persistence
    
    private func loadOverrides() {
        if let workdays = UserDefaults.standard.object(forKey: "CustomWorkdays") as? [Date] {
            customWorkdays = Set(workdays)
        }
        if let restDays = UserDefaults.standard.object(forKey: "CustomRestDays") as? [Date] {
            customRestDays = Set(restDays)
        }
    }
    
    private func saveOverrides() {
        UserDefaults.standard.set(Array(customWorkdays), forKey: "CustomWorkdays")
        UserDefaults.standard.set(Array(customRestDays), forKey: "CustomRestDays")
    }
}

struct CheckInView_Previews: PreviewProvider {
    static var previews: some View {
        CheckInView()
    }
}
