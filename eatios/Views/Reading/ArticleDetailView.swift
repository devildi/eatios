//
//  ArticleDetailView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI

struct ArticleDetailView: View {
    @ObservedObject var article: Article
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(article.title ?? "Untitled")
                    .font(.title)
                    .fontWeight(.bold)
                
                HStack {
                    Text(article.timestamp ?? Date(), style: .date)
                        .foregroundColor(.gray)
                    Spacer()
                }
                .font(.caption)
                
                Divider()
                
                Text(article.content ?? "No content")
                    .font(.body)
                    .lineSpacing(4)
            }
            .padding()
        }
        .navigationBarTitleDisplayMode(.inline)
        .accentColor(.black)
    }
}
