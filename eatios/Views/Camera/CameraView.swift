//
//  CameraView.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import SwiftUI
import CoreData
import AVFoundation
import Combine

struct CameraView: View {
    @Environment(\.managedObjectContext) private var viewContext
    
    @StateObject private var model = CameraViewModel()
    
    @State private var dragOffset = CGSize.zero
    @State private var capturedImageColor = Color.blue
    
    @Namespace private var animation // For Morphing Animation
    
    @State private var ballRotation: Double = 0
    
    // Spec: 3:4 Aspect Ratio
    let viewfinderAspectRatio: CGFloat = 3.0 / 4.0
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor(red: 0.96, green: 0.96, blue: 0.96, alpha: 1.0)) // F5F5F5
                    .ignoresSafeArea()
                
                VStack {
                    // Viewfinder
                    if model.capturedImage == nil {
                        ZStack {
                            if model.isPermissionGranted, let session = model.service.session {
                                CameraPreview(session: session)
                            } else {
                                RoundedRectangle(cornerRadius: 0)
                                    .fill(Color.gray)
                                    .overlay(
                                        Text("Camera Permission Denied")
                                            .foregroundColor(.white)
                                    )
                            }
                        }
                        .matchedGeometryEffect(id: "camera", in: animation) // Morph ID
                        .frame(width: UIScreen.main.bounds.width, height: UIScreen.main.bounds.width * (4.0 / 3.0))
                        // No padding here ensures 0 margin
                    }
                    
                    // Controls Area (Centered Button)
                    if model.capturedImage == nil {
                        VStack {
                            Spacer()
                            Button(action: {
                                withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                                    model.capturePhoto()
                                }
                            }) {
                                ZStack {
                                    Circle()
                                        .strokeBorder(Color.black, lineWidth: 4)
                                        .frame(width: 80, height: 80)
                                    Circle()
                                        .fill(Color.white)
                                        .frame(width: 70, height: 70)
                                }
                            }
                            Spacer()
                        }
                    } else {
                        Spacer()
                    }
                }
                
                // Captured "Photo" Ball
                if let image = model.capturedImage {
                    VStack {
                        Spacer()
                        ZStack {
                            // Layer 1: Labels
                            HStack {
                                Text("正餐")
                                    .foregroundColor(.black)
                                    .font(.headline)
                                    .opacity(dragOffset.width < -50 ? 1.0 : 0.5)
                                Spacer()
                                Text("小吃")
                                    .foregroundColor(.black)
                                    .font(.headline)
                                    .opacity(dragOffset.width > 50 ? 1.0 : 0.5)
                            }
                            .padding(.horizontal, 40)
                            
                            // Layer 2: Photo Ball
                            RoundedRectangle(cornerRadius: 40) // Circle
                                .fill(capturedImageColor)
                                .matchedGeometryEffect(id: "camera", in: animation) // Morph ID
                                .frame(width: 80, height: 80) // Spec: Diameter 80pt
                                .overlay(Text("Photo").font(.caption).foregroundColor(.white))
                                .rotationEffect(.degrees(ballRotation)) // Apply Rotation
                                .offset(dragOffset)
                                .gesture(
                                    DragGesture()
                                        .onChanged { value in
                                            // Axis Locking: Restrict movement to Left/Right or Up/Down
                                            if abs(value.translation.width) > abs(value.translation.height) {
                                                // Horizontal Dominant
                                                let maxOffset = (UIScreen.main.bounds.width / 2) - 40 // Screen Half - Ball Radius
                                                let clampedWidth = min(maxOffset, max(-maxOffset, value.translation.width))
                                                
                                                dragOffset = CGSize(width: clampedWidth, height: 0)
                                                ballRotation = clampedWidth // Rotate with drag
                                            } else {
                                                // Vertical Dominant
                                                dragOffset = CGSize(width: 0, height: value.translation.height)
                                                ballRotation = 0 // No rotation for vertical
                                            }
                                        }
                                        .onEnded { value in
                                            handleDragEnd(value)
                                        }
                                )
                        }
                        .padding(.top, 20)
                        
                        Spacer()
                        Text("Drag left for Meal, right for Snack")
                            .foregroundColor(.gray)
                            .padding(.bottom, 50)
                    }
                    .transition(.opacity) // Fade in controls, morph ball
                }
            }
            .navigationTitle("吃了什么")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                model.checkPermission()
            }
            .onDisappear {
                model.onDisappear()
            }
        }
    }
    
    func handleDragEnd(_ value: DragGesture.Value) {
        let threshold: CGFloat = 100 // Threshold to trigger
        
        if value.translation.width < -threshold {
            // Left: Main Meal
            saveEvent(type: "正餐")
        } else if value.translation.width > threshold {
            // Right: Snack
            saveEvent(type: "小吃")
        } else if abs(value.translation.height) > 150 {
             // Vertical Drag: Reset / Retake
             model.retakePhoto()
             resetCapture()
        } else {
             // Reset position
             withAnimation {
                 dragOffset = .zero
                 ballRotation = 0
             }
        }
    }
    
    func saveEvent(type: String) {
        let newEvent = Event(context: viewContext)
        newEvent.id = UUID()
        newEvent.timestamp = Date()
        newEvent.type = type
        
        if let image = model.capturedImage, let filename = model.saveImage(image) {
            newEvent.imagePath = filename
        }
        
        do {
            try viewContext.save()
            print("Saved event: \(type)")
            // Reset after save
            model.retakePhoto() 
            resetCapture()
        } catch {
            print("Error saving: \(error)")
        }
    }
    
    func resetCapture() {
        withAnimation {
            dragOffset = .zero
        }
    }
}

// MARK: - CameraViewModel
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

// MARK: - CameraService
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
        
        var settings = AVCapturePhotoSettings()
        
        // Improve capture speed
        if output.availablePhotoCodecTypes.contains(.hevc) {
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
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

// MARK: - CameraPreview
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    
    func makeUIView(context: Context) -> VideoPreviewView {
        let view = VideoPreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }
    
    func updateUIView(_ uiView: VideoPreviewView, context: Context) {
        
    }
}

class VideoPreviewView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }
    
    var previewLayer: AVCaptureVideoPreviewLayer {
        return layer as! AVCaptureVideoPreviewLayer
    }
}
