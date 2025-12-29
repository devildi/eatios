//
//  CameraViewModel.swift
//  eatios
//
//  Created by DevilDI on 2025/12/26.
//

import Combine
import Foundation

class CameraViewModel: ObservableObject {
    @Published var isPermissionGranted = false
    @Published var capturedImage: UIImage?
    
    let service = CameraService()
    
    func checkPermission() {
        service.requestPermission { [weak self] granted in
            DispatchQueue.main.async {
                self?.isPermissionGranted = granted
                if granted {
                    self?.service.startSession()
                }
            }
        }
    }
    
    func onDisappear() {
        service.stopSession()
    }
    
    func capturePhoto() {
        service.capturePhoto { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let image):
                    self?.capturedImage = image
                    self?.service.stopSession()
                case .failure(let error):
                    print("Error capturing photo: \(error)")
                }
            }
        }
    }
    
    func retakePhoto() {
        capturedImage = nil
        service.startSession()
    }
    
    func saveImage(_ image: UIImage) -> String? {
        guard let data = image.jpegData(compressionQuality: 0.8) else { return nil }
        
        let filename = UUID().uuidString + ".jpg"
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileURL = documentsDirectory.appendingPathComponent(filename)
        
        do {
            try data.write(to: fileURL)
            return filename // Return filename relative to documents
        } catch {
            print("Error saving image: \(error)")
            return nil
        }
    }
}
