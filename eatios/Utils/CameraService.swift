//
//  CameraService.swift
//  eatios
//
//  Created by DevilDI on 2025/12/26.
//

import Foundation
import AVFoundation

class CameraService: NSObject {
    var session: AVCaptureSession?
    var delegate: AVCapturePhotoCaptureDelegate?
    
    let output = AVCapturePhotoOutput()
    let previewLayer = AVCaptureVideoPreviewLayer()
    
    // Completion handler for captured photo
    var photoCaptureCompletionBlock: ((Result<UIImage, Error>) -> Void)?
    
    func requestPermission(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                completion(granted)
            }
        case .restricted, .denied:
            completion(false)
        case .authorized:
            completion(true)
        @unknown default:
            completion(false)
        }
    }
    
    func setupSession() {
        session = AVCaptureSession()
        guard let session = session else { return }
        
        session.beginConfiguration()
        session.sessionPreset = .photo // High quality photo preset
        
        // Add Input
        do {
            guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                print("No camera available")
                session.commitConfiguration()
                return
            }
            
            let input = try AVCaptureDeviceInput(device: camera)
            if session.canAddInput(input) {
                session.addInput(input)
            } else {
                print("Could not add video input")
                session.commitConfiguration()
                return
            }
        } catch {
            print("Error creating video input: \(error)")
            session.commitConfiguration()
            return
        }
        
        // Add Output
        if session.canAddOutput(output) {
            session.addOutput(output)
        } else {
            print("Could not add photo output")
            session.commitConfiguration()
            return
        }
        
        setupPreviewLayer()
        
        session.commitConfiguration()
    }
    
    private func setupPreviewLayer() {
        guard let session = session else { return }
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspectFill
    }
    
    func startSession() {
        guard let session = session else {
            setupSession()
            // If session is still nil after setup, return
            if session == nil { return }
            // Otherwise, start the session
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session?.startRunning()
            }
            return
        }
        
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                session.startRunning()
            }
        }
    }
    
    func stopSession() {
        guard let session = session, session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            session.stopRunning()
        }
    }
    
    func capturePhoto(completion: @escaping (Result<UIImage, Error>) -> Void) {
        // Ensure session is running
        guard let session = session, session.isRunning else {
            completion(.failure(CameraError.sessionNotRunning))
            return
        }
        
        self.photoCaptureCompletionBlock = completion
        
        let settings = AVCapturePhotoSettings()
        // Improve capture speed
        if output.availablePhotoCodecTypes.contains(.hevc) {
            settings.photoCodec = AVVideoCodecType.hevc
        }
        
        output.capturePhoto(with: settings, delegate: self)
    }
}

extension CameraService: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            photoCaptureCompletionBlock?(.failure(error))
            return
        }
        
        guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else {
            photoCaptureCompletionBlock?(.failure(CameraError.invalidImageData))
            return
        }
        
        photoCaptureCompletionBlock?(.success(image))
    }
}

enum CameraError: Error {
    case sessionNotRunning
    case invalidImageData
}
