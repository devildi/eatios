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
    
    // Calibration State
    @State private var showingCalibration = false
    @State private var showingDatePicker = false // Sub-state for popup
    @State private var calibrationInput = ""
    @State private var calibrationDeadline = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
    
    // Persisted Calibration Data
    @State private var calibratedHours: Double?
    @State private var calibratedDeadline: Date?
    
    
    
    enum ActiveAlert {
        case toggleStatus
        case deleteRecords
    }
    @State private var activeAlert: ActiveAlert = .toggleStatus
    
    @State private var checkInRecords: [Date] = []
    
    // Countdown State (Removing unused logic if needed, or keeping it but bypassing for now)
    @State private var checkInCountdown = 0
    @State private var isCheckInDisabled = false

    
    private let calendar = Calendar.current
    
    // Grid columns
    private let columns = Array(repeating: GridItem(.flexible()), count: 7)
    private let weekDays = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
    
    var body: some View {
        NavigationView {
             ZStack(alignment: .bottomTrailing) {
                 ScrollView {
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

                                              if isRestDay(normalizedDate) && !loadRecordsFromDisk(for: normalizedDate).isEmpty {
                                                  Circle()
                                                      .fill(Color.blue)
                                                      .frame(width: 4, height: 4)
                                                      .offset(y: 12)
                                              }
                                         }
                                     )
                                     .foregroundColor(isToday(date) ? .blue : .primary)
                                     .cornerRadius(8) // Rounded corners for square
                                     .onTapGesture(count: 2) {
                                         // Double Tap: Delete
                                         selectedDate = date
                                         activeAlert = .deleteRecords
                                         alertDate = normalizedDate
                                         showingAlert = true
                                     }
                                     .onTapGesture {
                                         // Single Tap: Select
                                         selectedDate = date
                                         loadCheckInRecords(for: date)
                                     }
                                     .onLongPressGesture {
                                         activeAlert = .toggleStatus
                                         alertDate = normalizedDate
                                         showingAlert = true
                                     }
                             }
                         }
                         .padding(.vertical, 10)
                         
                         // Statistics View
                         VStack(alignment: .leading, spacing: 10) {
                             let totalLogged: Double = calculateMonthlyLoggedHours()
                             let todayLogged: Double = calculateLoggedHours()
                             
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
                         
                     }
                     .padding(.horizontal)
                     
                     // Scrollable Text Container (Read-Only)
                     ScrollView {
                          VStack(alignment: .leading, spacing: 10) {
                              Text(formattedRecordsText)
                                  .font(.system(size: 14))
                                  .frame(maxWidth: .infinity, alignment: .leading)
                              
                              if let suggestion = getSuggestedClockOutTime() {
                                  Text(suggestion)
                                      .font(.system(size: 14, weight: .bold))
                                      .foregroundColor(.red)
                                      .frame(maxWidth: .infinity, alignment: .leading)
                              }
                          }
                      }
                     .frame(height: 100)
                     .padding()
                     .background(Color.gray.opacity(0.1))
                     .cornerRadius(8)
                     .padding(.top, 15) // Add spacing between boxes
                     .padding(.horizontal)
                     .padding(.bottom, 100) // Margin from FAB area
                 }
                 
                 // FAB
                 if isToday(selectedDate ?? Date()) {
                     Button(action: {
                         handleCheckIn()
                     }) {
                         Text(getButtonLabel())
                             .font(.system(size: 16, weight: .bold))
                             .foregroundColor(.white)
                             .frame(width: 100, height: 50)
                             .background(isCheckInDisabled ? Color.gray : (checkInRecords.count % 2 == 0 ? Color.blue : Color.black))
                             .cornerRadius(25)
                             .shadow(radius: 4)
                     }
                     .padding()
                     .padding(.bottom, 20) // Adjust for tab bar if needed
                     .disabled(isCheckInDisabled)
                 }
                  
                  // Calibration Popup Overlay
                  if showingCalibration {
                      Color.black.opacity(0.4)
                          .ignoresSafeArea()
                          .onTapGesture {
                              showingCalibration = false
                              showingDatePicker = false // Reset
                          }
                      
                      VStack(spacing: 20) {
                          if showingDatePicker {
                              // Date Picker Mode
                              Text("选择截止时间")
                                  .font(.headline)
                              
                              DatePicker("", selection: $calibrationDeadline, displayedComponents: [.date, .hourAndMinute])
                                  .datePickerStyle(WheelDatePickerStyle())
                                  .labelsHidden()
                              
                              Button(action: {
                                  showingDatePicker = false
                              }) {
                                  Text("确定")
                                      .foregroundColor(.white)
                                      .frame(maxWidth: .infinity)
                                      .padding()
                                      .background(Color.blue)
                                      .cornerRadius(8)
                              }
                          } else {
                              // Standard Input Mode
                              Text("校正工时")
                                  .font(.headline)
                                  .padding(.top, 5)
                              
                              TextField("请输入精确工时", text: $calibrationInput)
                                  .keyboardType(.decimalPad)
                                  .padding()
                                  .background(Color.white)
                                  .cornerRadius(8)
                                  .overlay(
                                      RoundedRectangle(cornerRadius: 8)
                                          .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                  )
                              
                              Button(action: {
                                  showingDatePicker = true
                              }) {
                                  HStack {
                                      Text("截止日：")
                                      
                                      // Conditional Date Format
                                      let dateString: String = {
                                          let formatter = DateFormatter()
                                          if Calendar.current.isDateInToday(calibrationDeadline) {
                                              formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
                                          } else {
                                              formatter.dateFormat = "yyyy-MM-dd"
                                          }
                                          return formatter.string(from: calibrationDeadline)
                                      }()
                                      
                                      Text(dateString)
                                  }
                                  .foregroundColor(.primary)
                                  .frame(maxWidth: .infinity)
                                  .padding()
                                  .background(Color.white)
                                  .cornerRadius(8)
                                  .overlay(
                                      RoundedRectangle(cornerRadius: 8)
                                          .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                  )
                              }
                              
                              HStack(spacing: 20) {
                                  Button(action: {
                                      showingCalibration = false
                                  }) {
                                      Text("取消")
                                          .foregroundColor(.gray)
                                          .frame(maxWidth: .infinity)
                                          .padding()
                                          .background(Color.gray.opacity(0.1))
                                          .cornerRadius(8)
                                  }
                                  
                                  Button(action: {
                                      // Submit logic
                                      if let hours = Double(calibrationInput) {
                                          saveCalibration(hours: hours, deadline: calibrationDeadline)
                                          showingCalibration = false
                                          calibrationInput = "" // Clear input
                                      }
                                  }) {
                                      Text("确定")
                                          .foregroundColor(.white)
                                          .frame(maxWidth: .infinity)
                                          .padding()
                                          .background(Color.blue)
                                          .cornerRadius(8)
                                  }
                              }
                          }
                      }
                      .padding()
                      .background(Color.white)
                      .cornerRadius(12)
                      .padding(.horizontal, 30)
                      .shadow(radius: 10)
                      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                  }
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
                         showingCalibration = true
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
                 
                 switch activeAlert {
                 case .toggleStatus:
                     let isCurrentlyRest = isRestDay(date)
                     let title = isCurrentlyRest ? "是否更改为工作日？" : "是否更改为休息日？"
                     return Alert(
                         title: Text(title),
                         primaryButton: .default(Text("确认")) {
                             toggleDayStatus(date)
                         },
                         secondaryButton: .cancel(Text("取消"))
                     )
                 case .deleteRecords:
                     let formatter = DateFormatter()
                     formatter.dateFormat = "yyyy-MM-dd"
                     let dateString = formatter.string(from: date)
                     return Alert(
                         title: Text("确认删除"),
                         message: Text("是否删除 \(dateString) 的所有打卡记录？"),
                         primaryButton: .destructive(Text("删除")) {
                             deleteRecords(for: date)
                         },
                         secondaryButton: .cancel(Text("取消"))
                     )
                 }
             }
             .onAppear {
                 performMonthlyCleanup()
                 loadOverrides()
                 loadCalibration()
                 loadCheckInRecords()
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
    
    private func calculateLoggedHours() -> Double {
        return calculateHours(for: checkInRecords)
    }
    
    private func saveCalibration(hours: Double, deadline: Date) {
        calibratedHours = hours
        calibratedDeadline = deadline
        UserDefaults.standard.set(hours, forKey: "calibrationHours")
        UserDefaults.standard.set(deadline.timeIntervalSince1970, forKey: "calibrationDeadline")
    }
    
    private func loadCalibration() {
        if UserDefaults.standard.object(forKey: "calibrationHours") != nil {
             calibratedHours = UserDefaults.standard.double(forKey: "calibrationHours")
        }
        if UserDefaults.standard.object(forKey: "calibrationDeadline") != nil {
            let timestamp = UserDefaults.standard.double(forKey: "calibrationDeadline")
            calibratedDeadline = Date(timeIntervalSince1970: timestamp)
        }
    }
    
    private func calculateMonthlyLoggedHours() -> Double {
        let now = Date()
        
        // Base hours from calibration (default 0)
        var totalHours: Double = calibratedHours ?? 0.0
        let effectiveDeadline = calibratedDeadline ?? Date.distantPast
        
        // Filter days: All days <= Today (Don't exclude rest days, as OT counts)
        let validDays = daysInMonth.filter { date in
            calendar.compare(date, to: now, toGranularity: .day) != .orderedDescending
        }
        
        for date in validDays {
            // Load records directly from disk
            let records = loadRecordsFromDisk(for: date).sorted()
            guard !records.isEmpty else { continue }
            
            // Calculate segments
            for i in stride(from: 0, to: records.count - 1, by: 2) {
                let start = records[i]
                let end = records[i+1]
                
                // CRITICAL LOGIC:
                // Only count pairs that END AFTER the deadline.
                // If End <= Deadline, it is assumed covered by the 'calibratedHours'.
                if end > effectiveDeadline {
                   // Calculate duration normally (from start to end)
                   // Logic check: What if Start < Deadline < End?
                   // User Requirement: "Include paired timestamps... within scope"
                   // Simpler interpretation: If this pair is VALID (End > Deadline), we count its FULL duration?
                   // No, User said: "Today's timestamps... before is covered".
                   // Actually, User's example: 12:10-12:55 (Covered). 13:35-NewEnd (New).
                   // This implies whole pairs are evaluated.
                   // If a pair is {12:00 - 13:00} and Deadline is 12:30?
                   // Based on "Cover local records... up to selected date", strict timestamp comparison suggests:
                   // The calibration REPLACES everything before it.
                   // But practically, if I override "Month until Yesterday", today is fresh.
                   // If I override "Today @ 12:00", then 9-11 is covered. 13-17 is new.
                   // It is safest to count the pair fully if it ends after deadline.
                   totalHours += end.timeIntervalSince(start) / 3600.0
                }
            }
        }
        
        return totalHours
    }
    
    private func calculateMonthlyExpectedHours() -> Double {
        let now = Date()
        let validDays = daysInMonth.filter { date in
            !isRestDay(date) &&
            calendar.compare(date, to: now, toGranularity: .day) != .orderedDescending
        }
        return Double(validDays.count) * 7.5
    }
    
    private func getSuggestedClockOutTime() -> String? {
        // Only show if viewing Today
        guard isToday(selectedDate ?? Date()) else { return nil }
        
        // Only show if currently clocked in (odd records)
        guard checkInRecords.count % 2 != 0, let lastClockIn = checkInRecords.last else { return nil }
        
        let logged = calculateMonthlyLoggedHours()
        let expected = calculateMonthlyExpectedHours()
        
        // Only show if in deficit
        guard logged < expected else { return nil }
        
        let deficitHours = expected - logged
        // Add deficit to current logged hours to get target? 
        // No, `logged` includes COMPLETED sessions + Current session is NOT included yet (because odd).
        // So actually: Expected = (Completed Hours) + (Current Session Duration)
        // We want to find "Clock Out Time" such that total = Expected.
        // Current Total = `logged` (which is sum of completed pairs).
        // Needed Session Duration = Expected - Logged.
        // Target Time = Last Clock In + Needed Session Duration.
        
        let deficitSeconds = deficitHours * 3600
        let targetDate = lastClockIn.addingTimeInterval(deficitSeconds)
        
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        
        let calendar = Calendar.current
        if calendar.isDateInToday(targetDate) {
            return "建议下班时间：\(formatter.string(from: targetDate))"
        } else if calendar.isDateInTomorrow(targetDate) {
            return "建议下班时间：明天 \(formatter.string(from: targetDate))"
        } else if let dayAfterTomorrow = calendar.date(byAdding: .day, value: 2, to: Date()), calendar.isDate(targetDate, inSameDayAs: dayAfterTomorrow) {
             return "建议下班时间：后天 \(formatter.string(from: targetDate))"
        } else {
            let dateDetailsFormatter = DateFormatter()
            dateDetailsFormatter.dateFormat = "MM-dd HH:mm:ss"
            return "建议下班时间：\(dateDetailsFormatter.string(from: targetDate))"
        }
    }
    
    private func calculateHours(for records: [Date]) -> Double {
        guard !records.isEmpty else { return 0.0 }
        
        var totalDuration: TimeInterval = 0
        let sortedRecords = records.sorted()
        
        // Iterate in pairs
        for i in stride(from: 0, to: sortedRecords.count - 1, by: 2) {
            let start = sortedRecords[i]
            let end = sortedRecords[i+1]
            totalDuration += end.timeIntervalSince(start)
        }
        
        return totalDuration / 3600.0
    }
    
    private func getNextActionText() -> String {
        return checkInRecords.count % 2 == 0 ? "上班" : "下班"
    }
    
    private func handleCheckIn() {
        let now = Date()
        // Always save to Today
        var todayRecords = loadRecordsFromDisk(for: now)
        todayRecords.append(now)
        saveRecordsToDisk(todayRecords, for: now)
        
        // Only update UI if viewing Today
        if Calendar.current.isDateInToday(selectedDate ?? now) {
             checkInRecords = todayRecords
        }
        
        startCheckInCountdown()
    }
    
    // MARK: - Auto Cleanup
    private func performMonthlyCleanup() {
        let today = Date()
        let calendar = Calendar.current
        
        // Only trigger on the 1st of the month
        guard calendar.component(.day, from: today) == 1 else { return }
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM"
        let currentMonthKey = dateFormatter.string(from: today)
        
        // Check if already cleaned up for this month
        let lastCleanup = UserDefaults.standard.string(forKey: "lastCleanupMonth")
        guard lastCleanup != currentMonthKey else { return }
        
        // --- Perform Cleanup ---
        
        // 1. Identify "Last Month"
        guard let lastMonthDate = calendar.date(byAdding: .month, value: -1, to: today),
              let range = calendar.range(of: .day, in: .month, for: lastMonthDate) else { return }
        
        let keyFormatter = DateFormatter()
        keyFormatter.dateFormat = "yyyy-MM-dd"
        
        // 2. Iterate all days of last month
        for day in 1...range.count {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: calendar.date(from: calendar.dateComponents([.year, .month], from: lastMonthDate))!) {
                let dateKey = keyFormatter.string(from: date)
                
                // Remove Check-in Records
                UserDefaults.standard.removeObject(forKey: "checkInRecords_\(dateKey)")
                
                // Remove from local Sets (Overrides)
                // Since Sets are memory-based but persisted via `saveOverrides`
                // We should modify the Set.
                if customWorkdays.contains(date) { customWorkdays.remove(date) }
                if customRestDays.contains(date) { customRestDays.remove(date) }
            }
        }
        
        // 3. Save modified Overrides
        saveOverrides()
        
        // 4. Reset Calibration if it was from last month?
        // Logic: Calibrated data is persistent. If month changes, does last month's calibration apply?
        // User said "Clear ALL local data of last month".
        // If calibrationDeadline was in last month, we should probably clear it.
        if let deadline = calibratedDeadline, calendar.isDate(deadline, equalTo: lastMonthDate, toGranularity: .month) {
            calibratedHours = nil
            calibratedDeadline = nil
            UserDefaults.standard.removeObject(forKey: "calibrationHours")
            UserDefaults.standard.removeObject(forKey: "calibrationDeadline")
        }
        
        // Update Flag
        UserDefaults.standard.set(currentMonthKey, forKey: "lastCleanupMonth")
    }
    
    private func getButtonLabel() -> String {
        let baseText = getNextActionText()
        if isCheckInDisabled {
            return "\(baseText) (\(checkInCountdown)s)"
        }
        return baseText
    }
    
    private var formattedRecordsText: String {
        if checkInRecords.isEmpty {
            let dateToDisplay = selectedDate ?? Date()
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            return "\(formatter.string(from: dateToDisplay))：无打卡记录"
        }
        
        var text = ""
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        
        for (index, date) in checkInRecords.enumerated() {
            let type = (index % 2 == 0) ? "上班" : "下班"
            let timeString = formatter.string(from: date)
            text += "\(index + 1). \(type)：\(timeString)\n"
        }
        
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    // MARK: - Persistence
    
    // MARK: - Persistence
    
    private func checkInKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return "CheckInRecords_\(formatter.string(from: date))"
    }
    
    private func loadCheckInRecords(for date: Date = Date()) {
        checkInRecords = loadRecordsFromDisk(for: date)
    }
    
    private func loadRecordsFromDisk(for date: Date) -> [Date] {
        let key = checkInKey(for: date)
        if let data = UserDefaults.standard.array(forKey: key) as? [Date] {
            return data
        }
        return []
    }
    
    private func saveRecordsToDisk(_ records: [Date], for date: Date) {
        let key = checkInKey(for: date)
        UserDefaults.standard.set(records, forKey: key)
    }
    
    private func deleteRecords(for date: Date) {
        let key = checkInKey(for: date)
        UserDefaults.standard.removeObject(forKey: key)
        
        // Refresh UI
        loadCheckInRecords(for: date)
        
        // If we deleted Today's record, and we are viewing Today, update handleCheckIn state? 
        // Actually loadCheckInRecords updates `checkInRecords`, which drives UI. 
        // We might want to reset `alertDate` or `selectedDate`.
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
