//
//  ReadingView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI
import CoreData

struct ReadingView: View {
    @Environment(\.managedObjectContext) private var viewContext
    
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Article.timestamp, ascending: false)],
        animation: .default)
    private var articles: FetchedResults<Article>
    
    @State private var showingAddAlert = false

    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemGroupedBackground) // Light gray background
                    .ignoresSafeArea()
                
                if articles.isEmpty {
                    VStack {
                        Image(systemName: "book.closed")
                            .font(.system(size: 50))
                            .foregroundColor(.gray)
                            .padding(.bottom, 8)
                        Text("No articles today")
                            .foregroundColor(.gray)
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(articles) { article in
                                NavigationLink(destination: ArticleDetailView(article: article)) {
                                    ArticleCard(article: article)
                                }
                                .padding(.horizontal, 16)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            deleteItem(article)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                        .padding(.top, 16)
                    }
                }
                
                // FAB
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: {
                            showingAddAlert = true
                        }) {
                            Image(systemName: "plus")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 56, height: 56)
                                .background(Color.blue)
                                .clipShape(Circle())
                                .shadow(radius: 4)
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("每日阅读")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Text("今日已读 \(todayReadCount) 篇")
                        .font(.body)
                        .foregroundColor(.black)
                }
            }
            .sheet(isPresented: $showingAddAlert) {
                AddArticleView()
            }
        }
    }
    
    private var todayReadCount: Int {
        let calendar = Calendar.current
        return articles.filter {
            guard let date = $0.timestamp else { return false }
            return calendar.isDateInToday(date)
        }.count
    }
    
    // addArticle moved to AddArticleView
    
    private func deleteItem(_ item: Article) {
        withAnimation {
            viewContext.delete(item)
            do {
                try viewContext.save()
            } catch {
                let nsError = error as NSError
                print("Unresolved error \(nsError), \(nsError.userInfo)")
            }
        }
    }
}

struct ArticleCard: View {
    @ObservedObject var article: Article
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(article.title ?? "Untitled")
                    .font(.headline)
                    .fontWeight(.bold)
                    .lineLimit(1)
                    .foregroundColor(.primary)
                
                Text(article.timestamp ?? Date(), style: .date)
                    .font(.footnote)
                    .foregroundColor(.gray)
            }
            Spacer()
            // Chevron removed (handled by NavigationLink)
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 1)
    }
}
