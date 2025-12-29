//
//  eatiosApp.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI

@main
struct eatiosApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
