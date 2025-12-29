import SwiftUI

struct EventDetailPopup: View {
    var events: [Event]
    var onClose: () -> Void
    var onDelete: (Event) -> Void
    
    @Environment(\.managedObjectContext) private var viewContext
    @State private var currentIndex = 0
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture {
                    onClose()
                }
            
            VStack {
                Spacer()
                
                TabView(selection: $currentIndex) {
                    ForEach(Array(events.enumerated()), id: \.element.objectID) { index, event in
                        EventDetailCard(event: event, onDelete: {
                            onDelete(event)
                        })
                        .tag(index)
                        .padding(.horizontal, 40) // Padding for card visible area
                    }
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .always))
                .frame(height: 520) // Increased height to allow 3:4 image to fill width
                
                Spacer()
            }
        }
        .onAppear {
            currentIndex = events.count - 1
        }
    }
}

struct EventDetailCard: View {
    @ObservedObject var event: Event
    var onDelete: () -> Void
    @Environment(\.managedObjectContext) private var viewContext
    
    var body: some View {
        VStack(spacing: 20) {
            // Info Row: Title/Time + Toggle Button
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(displayType(event.type))
                        .font(.title2)
                        .bold()
                    
                    Text(event.timestamp ?? Date(), style: .time)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Button(action: toggleType) {
                    Text(isMeal ? "转为小吃" : "转为正餐")
                        .font(.subheadline.bold()) 
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.blue)
                        .cornerRadius(16)
                }
            }
            .padding(.horizontal, 4)
            
            // Image Container
            ZStack(alignment: .topTrailing) {
                // 3:4 Image Placeholder/Content
                Rectangle()
                    .fill(Color.gray.opacity(0.2))
                    .aspectRatio(3.0/4.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay(
                        Group {
                            if let imagePath = event.imagePath, !imagePath.isEmpty,
                               let uiImage = UIImage(contentsOfFile: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(imagePath).path) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                Image(systemName: "photo")
                                    .font(.largeTitle)
                                    .foregroundColor(.gray)
                            }
                        }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Delete Button
                Button(action: onDelete) {
                    Image(systemName: "trash.circle.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.red)
                        .background(Color.white.clipShape(Circle()))
                }
                .padding(.top, 10)
                .padding(.trailing, 10)
            }
            .padding(.horizontal, 4)
        }
        .padding(24)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(radius: 10)
        // No external padding here, parent handles it
    }
    
    private var isMeal: Bool {
        let type = event.type ?? ""
        return type == "正餐" || type == "MainMeal" || type == "Main Meal"
    }
    
    private func toggleType() {
        event.type = isMeal ? "Snack" : "MainMeal" // Use standard English keys when toggling back? Or maintain "正餐"? 
        // Best to use localized "小吃" / "正餐" as that seems to be the iOS app convention for local editing.
        // Wait, if I convert TO snack, it should probably be "小吃".
        // If I convert TO meal, it should probably be "正餐".
        event.type = isMeal ? "小吃" : "正餐"
        do {
            try viewContext.save()
        } catch {
            print("Error saving context: \(error)")
        }
    }
    
    private func displayType(_ type: String?) -> String {
        guard let type = type else { return "未知" }
        if type == "MainMeal" || type == "Main Meal" { return "正餐" }
        if type == "Snack" { return "小吃" }
        return type
    }
}
