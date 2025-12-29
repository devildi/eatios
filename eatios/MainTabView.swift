//
//  MainTabView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            ReadingView()
                .tabItem {
                    Label("阅读", systemImage: "house.fill")
                }
            
            ListeningView()
                .tabItem {
                    Label("听力", systemImage: "headphones")
                }
            
            CameraView()
                .tabItem {
                    Label("相机", systemImage: "camera.fill")
                }
            
            CheckInView()
                .tabItem {
                    Label("打卡", systemImage: "checkmark.circle.fill")
                }
            
            ProfileView()
                .tabItem {
                    Label("我的", systemImage: "person.fill")
                }
        }
    }
}

struct MainTabView_Previews: PreviewProvider {
    static var previews: some View {
        MainTabView()
    }
}
