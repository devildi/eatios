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

    
    enum CapturePhase {
        case preview
        case shrinking
        case buttonMoving
        case finished
        case resetting // New phase for expansion
    }
    
    @State private var capturePhase: CapturePhase = .preview
    
    @Namespace private var animation // For Morphing Animation
    
    @State private var ballRotation: Double = 0
    @State private var showToast = false
    @State private var toastMessage = ""
    
    // Spec: 3:4 Aspect Ratio
    let viewfinderAspectRatio: CGFloat = 3.0 / 4.0
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor(red: 0.96, green: 0.96, blue: 0.96, alpha: 1.0)) // F5F5F5
                    .ignoresSafeArea()
                
                ZStack {

                    // Viewfinder (Always Present)
                    ZStack {
                        if model.isPermissionGranted {
                            if let session = model.service.session {
                                CameraPreview(session: session)
                            } else {
                                RoundedRectangle(cornerRadius: 0)
                                    .fill(Color.gray)
                                    .overlay(
                                        Text("Camera Starting...")
                                            .foregroundColor(.white)
                                    )
                            }
                        } else {
                            RoundedRectangle(cornerRadius: 0)
                                .fill(Color.gray)
                                .overlay(
                                    Text("Camera Permission Denied")
                                        .foregroundColor(.white)
                                )
                        }
                    }
                    // Animation Logic: Shrink to circle
                    .frame(
                        width: (capturePhase == .preview || capturePhase == .resetting) ? UIScreen.main.bounds.width : 80,
                        height: (capturePhase == .preview || capturePhase == .resetting) ? UIScreen.main.bounds.width * (4.0 / 3.0) : 80
                    )
                    .clipShape(RoundedRectangle(cornerRadius: (capturePhase == .preview || capturePhase == .resetting) ? 0 : 40))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: (capturePhase == .preview) ? .top : .center)
                    
                    // Controls Area
                    if capturePhase != .finished {
                        VStack(spacing: 0) {
                            // Placeholder for Viewfinder Area
                            Color.clear
                                .frame(height: UIScreen.main.bounds.width * (4.0 / 3.0))
                                .allowsHitTesting(false)
                            
                            // Remaining Space - Centered Button
                            VStack {
                                Spacer()
                                Button(action: {
                                    // Stage 1: Shrink
                                    withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                                        capturePhase = .shrinking
                                    }
                                    
                                    model.capturePhoto()
                                    
                                    // Stage 2: Button Moves Up (after 0.3s)
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                        withAnimation(.easeIn(duration: 0.3)) {
                                            capturePhase = .buttonMoving
                                        }
                                    }
                                    
                                    // Stage 3: Finish (after 0.6s total)
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                        // No animation needed for state switch effectively, 
                                        // but we want the result view to appear.
                                        withAnimation {
                                            capturePhase = .finished
                                        }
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
                                // Controls only enabled if session is running? Or just keep them.
                                .disabled(!model.isPermissionGranted || model.service.session == nil)
                                .opacity((model.isPermissionGranted && model.service.session != nil) ? 1 : 0.5)
                                // Animation Logic: Move Button
                                // Initial: Centered in bottom area (below Viewfinder)
                                // Target: Center of Content (which is Viewfinder Center)
                                // Move Distance = Up by Half Viewfinder Height
                                .offset(y: (capturePhase == .buttonMoving) ? -(UIScreen.main.bounds.width * (4.0 / 3.0) / 2) : 0)
                                .opacity((capturePhase == .buttonMoving) ? 0 : 1)
                                
                                Spacer()
                            }
                        }
                    }
                }
                
                // Captured "Photo" Ball
                if capturePhase == .finished, let image = model.capturedImage {
                    // Ball Container - Centered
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
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 80, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 40))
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
                                            // Boundary Constraints:
                                            // Prevent dragging too high (AppBar) or too low (Bottom Bar)
                                            // Center is 0. Screen Height ~800+.
                                            // Safe Area Top ~100, Bottom ~100. Center to Top is ~300.
                                            // Let's limit to +/- 250 to keep it well within the "middle area".
                                            let maxVerticalDrag: CGFloat = 250
                                            let clampedHeight = min(maxVerticalDrag, max(-maxVerticalDrag, value.translation.height))
                                            
                                            dragOffset = CGSize(width: 0, height: clampedHeight)
                                            ballRotation = 0 // No rotation for vertical
                                        }
                                    }
                                    .onEnded { value in
                                        handleDragEnd(value)
                                    }
                            )
                    }
                    .transition(.opacity) // Fade in controls, morph ball
                    

                }
            }
            .navigationTitle("吃了什么")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                model.onViewAppear()
            }
            .onDisappear {
                model.onDisappear()
            }
            .toast(isPresented: $showToast, message: toastMessage)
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
        let now = Date()
        newEvent.timestamp = now
        newEvent.type = type
        
        if let image = model.capturedImage, let filename = model.saveImage(image) {
            newEvent.imagePath = filename
        }
        
        do {
            try viewContext.save()
            print("Saved event: \(type)")
            
            // Show Toast
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            let timeString = formatter.string(from: now)
            toastMessage = "\(timeString)添加\(type)"
            withAnimation {
                showToast = true
            }
            
            // Reset after save
            resetCapture()
        } catch {
            print("Error saving: \(error)")
        }
    }
    
    func resetCapture() {
        // Reverse Animation: Expand from Center Circle directly back to Top Rect
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
            dragOffset = .zero
            capturePhase = .preview
        }
        
        // Restart session after animation starts (or slightly later to be safe)
        // Since we are keeping session running now, we just need to clear the captured image.
        // Wait for animation to cover the "switch"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
             model.retakePhoto() 
        }
    }
}

// MARK: - CameraViewModel
class CameraViewModel: ObservableObject {
    @Published var isPermissionGranted = false
    @Published var capturedImage: UIImage?
    
    let service = CameraService()
    
    func onViewAppear() {
        if isPermissionGranted {
            service.startSession { [weak self] in
                DispatchQueue.main.async {
                    self?.objectWillChange.send()
                }
            }
        } else {
            checkPermission()
        }
    }

    func checkPermission() {
        service.requestPermission { [weak self] granted in
            DispatchQueue.main.async {
                self?.isPermissionGranted = granted
                if granted {
                    self?.service.startSession {
                        DispatchQueue.main.async {
                            self?.objectWillChange.send()
                        }
                    }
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
                    // Keep session running for live underlay
                    // self?.service.stopSession()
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
    
    private let sessionQueue = DispatchQueue(label: "camera.session.queue", qos: .userInitiated)
    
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
    
    private func setupSession() {
        let session = AVCaptureSession()
        
        session.beginConfiguration()
        // Optimize startup speed: Use .high initially instead of .photo
        // .photo preset can take significantly longer to initialize on some devices.
        session.sessionPreset = .high
        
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
        
        self.session = session // Assign to property
        setupPreviewLayer()
        
        session.commitConfiguration()
    }
    
    private func setupPreviewLayer() {
        guard let session = session else { return }
        // Note: This layer is internal to Service and likely unused by SwiftUI which uses its own.
        // Keeping it for consistency with original code.
        DispatchQueue.main.async { [weak self] in
            self?.previewLayer.session = session
            self?.previewLayer.videoGravity = .resizeAspectFill
        }
    }
    
    func startSession(completion: (() -> Void)? = nil) {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            if self.session == nil {
                self.setupSession()
            }
            
            if let session = self.session, !session.isRunning {
                session.startRunning()
            }
            
            completion?()
        }
    }
    
    // Pre-warm session configuration without starting data flow
    func prepareSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.session == nil {
                self.setupSession()
            }
        }
    }
    
    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self = self, let session = self.session, session.isRunning else { return }
            session.stopRunning()
        }
    }
    
    func capturePhoto(completion: @escaping (Result<UIImage, Error>) -> Void) {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            // Ensure session is running
            guard let session = self.session, session.isRunning else {
                completion(.failure(CameraError.sessionNotRunning))
                return
            }
            
            self.photoCaptureCompletionBlock = completion
            
            var settings = AVCapturePhotoSettings()
            
            // Improve capture speed
            if self.output.availablePhotoCodecTypes.contains(.hevc) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            }
            
            self.output.capturePhoto(with: settings, delegate: self)
        }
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
        if uiView.previewLayer.session != session {
            uiView.previewLayer.session = session
        }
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

// MARK: - Toast Component (Embedded)
struct ToastView: View {
    let message: String
    
    var body: some View {
        Text(message)
            .padding()
            .background(Color.black.opacity(0.8))
            .foregroundColor(.white)
            .cornerRadius(8)
            .transition(.opacity)
            .padding(.top, 50)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct ToastModifier: ViewModifier {
    @Binding var isPresented: Bool
    let message: String
    let duration: TimeInterval
    
    func body(content: Content) -> some View {
        ZStack {
            content
            
            if isPresented {
                ToastView(message: message)
                    .zIndex(100) // Ensure it's on top
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                            withAnimation {
                                isPresented = false
                            }
                        }
                    }
            }
        }
        .animation(.easeInOut, value: isPresented)
    }
}

extension View {
    func toast(isPresented: Binding<Bool>, message: String, duration: TimeInterval = 2.0) -> some View {
        self.modifier(ToastModifier(isPresented: isPresented, message: message, duration: duration))
    }
}
