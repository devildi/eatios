//
//  AddArticleView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI
import CoreData

struct AddArticleView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) private var dismiss
    
    @State private var urlInput: String = ""
    @State private var titleInput: String = ""
    @State private var contentInput: String = ""
    @State private var isParsing: Bool = false
    @State private var parseError: String? = nil
    @State private var hasParsed: Bool = false
    @State private var showToast: Bool = false
    @State private var toastMessage: String = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("URL")) {
                    TextField("文章链接 (Article URL)", text: $urlInput)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    
                    if isParsing {
                        HStack {
                            ProgressView()
                            Text("解析中 (Parsing)...")
                                .foregroundColor(.gray)
                        }
                    } else {
                        Button("解析 (Analysis)") {
                            parseURL()
                        }
                        .disabled(urlInput.isEmpty)
                    }
                    
                    if let error = parseError {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.caption)
                    }
                }
                
                if hasParsed {
                    Section(header: Text("Article Details")) {
                        TextField("标题 (Title)", text: $titleInput)
                        
                        TextEditor(text: $contentInput)
                            .frame(height: 200)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                            )
                    }
                    
                    Section {
                        Button("确认 (Confirm)") {
                            confirmAdd()
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .foregroundColor(.blue)
                    }
                }
            }
            .navigationTitle("添加文章")
            .navigationBarItems(leading: Button("Cancel") {
                dismiss()
            })
            .overlay(
                // Simple Toast Overlay
                VStack {
                    if showToast {
                        Text(toastMessage)
                            .padding()
                            .background(Color.black.opacity(0.8))
                            .foregroundColor(.white)
                            .cornerRadius(8)
                            .transition(.opacity)
                            .padding(.top, 50)
                            .onAppear {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                    withAnimation { showToast = false }
                                }
                            }
                    }
                    Spacer()
                }
                .animation(.easeInOut, value: showToast)
            )
        }
    }
    
    private func parseURL() {
        guard !urlInput.isEmpty else { return }
        
        isParsing = true
        parseError = nil
        
        Task {
            do {
                let result = try await ArticleParser.shared.parse(urlStr: urlInput)
                DispatchQueue.main.async {
                    self.titleInput = result.title
                    self.contentInput = result.content
                    self.hasParsed = true
                    self.isParsing = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.parseError = "Parsing failed: \(error.localizedDescription)"
                    self.isParsing = false
                }
            }
        }
    }
    
    private func confirmAdd() {
        // Duplicate Check
        let fetchRequest = NSFetchRequest<Article>(entityName: "Article")
        fetchRequest.predicate = NSPredicate(format: "title == %@", titleInput)
        
        do {
            let matches = try viewContext.fetch(fetchRequest)
            if !matches.isEmpty {
                // Duplicate found
                self.toastMessage = "Article already exists!"
                withAnimation { self.showToast = true }
            } else {
                // Save new article
                let newArticle = Article(context: viewContext)
                newArticle.id = UUID()
                newArticle.timestamp = Date()
                newArticle.title = titleInput
                newArticle.content = contentInput
                newArticle.url = urlInput
                
                try viewContext.save()
                dismiss() // Close sheet
            }
        } catch {
            self.toastMessage = "Error saving: \(error.localizedDescription)"
            withAnimation { self.showToast = true }
        }
    }
}
