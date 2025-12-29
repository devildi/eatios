//
//  SimpleHTTPServer.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import Foundation
import Network

class SimpleHTTPServer: ObservableObject {
    private var listener: NWListener?
    @Published var isRunning = false
    @Published var port: UInt16 = 0
    @Published var ipAddress: String = "Unknown"
    @Published var lastLog: String = "" // Debug Log
    
    private var connections: [UUID: NWConnection] = [:]
    private let queue = DispatchQueue(label: "server.queue")
    
    var dataProvider: (() -> Data?)?
    var tempFileURL: URL? // File to clean up on stop
    
    deinit {
        stop()
    }
    
    func start(port: UInt16 = 8080) {
        do {
            let listener = try NWListener(using: .tcp, on: NWEndpoint.Port(integerLiteral: port))
            self.listener = listener
            
            listener.stateUpdateHandler = { newState in
                switch newState {
                case .ready:
                    DispatchQueue.main.async {
                        self.isRunning = true
                        self.port = listener.port?.rawValue ?? 0
                        self.ipAddress = self.getWiFiAddress() ?? "localhost"
                        print("Server ready on \(self.ipAddress):\(self.port)")
                    }
                case .failed(let error):
                    print("Server failed: \(error)")
                    self.stop()
                default:
                    break
                }
            }
            
            listener.newConnectionHandler = { newConnection in
                self.handleConnection(newConnection)
            }
            
            listener.start(queue: .global())
            
        } catch {
            print("Failed to create listener: \(error)")
        }
    }
    
    func stop() {
        listener?.cancel()
        listener = nil
        
        // Cleanup temp file
        if let url = tempFileURL {
            try? FileManager.default.removeItem(at: url)
            tempFileURL = nil
            print("Cleaned up temp file at \(url)")
        }
        
        DispatchQueue.main.async {
            self.isRunning = false
        }
    }
    
    private func handleConnection(_ connection: NWConnection) {
        let id = UUID()
        let msg = "New connection from: \(connection.endpoint)"
        print(msg)
        DispatchQueue.main.async { self.lastLog = msg + "\n" + self.lastLog }
        
        queue.async {
            self.connections[id] = connection
        }
        
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                print("Connection ready: \(connection.endpoint)")
            case .failed(let error):
                let param = "Connection failed: \(error)"
                print(param)
                DispatchQueue.main.async { self.lastLog = param + "\n" + self.lastLog }
                self.removeConnection(id)
            case .cancelled:
                print("Connection cancelled")
                self.removeConnection(id)
            default:
                break
            }
        }
        
        connection.start(queue: .global())
        
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
            if let data = data {
                let logMsg = "Received \(data.count) bytes"
                print(logMsg)
                DispatchQueue.main.async { self.lastLog = logMsg + "\n" + self.lastLog }
                
                if let request = String(data: data, encoding: .utf8) {
                    print("Received Request: \(request.split(separator: "\n").first ?? "")")
                    
                    // Simple Router
                    if request.contains("GET /backup.zip") {
                        // Serve ZIP
                        self.sendResponse(connection: connection, status: "200 OK", contentType: "application/zip", content: self.dataProvider?())
                    } else if request.contains("GET /backup.json") {
                        // Keep JSON for backward compat or debug
                        self.sendResponse(connection: connection, status: "200 OK", contentType: "application/json", content: nil) // We might not want to serve json here if we build zip
                    } else {
                        self.sendResponse(connection: connection, status: "404 Not Found", content: nil)
                    }
                } else {
                    let errMsg = "Received non-UTF8 data (HTTPS handshake?)"
                    print(errMsg)
                    DispatchQueue.main.async { self.lastLog = errMsg + "\n" + self.lastLog }
                }
            }
            if isComplete || error != nil {
                if let error = error {
                    print("Receive error: \(error)")
                }
                connection.cancel()
            }
        }
    }
    
    private func removeConnection(_ id: UUID) {
        queue.async {
            self.connections.removeValue(forKey: id)
        }
    }
    
    private func sendResponse(connection: NWConnection, status: String, contentType: String = "text/plain", content: Data?) {
        let body = content ?? Data()
        let headers = [
            "HTTP/1.1 \(status)",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Connection: close",
            "\r\n"
        ].joined(separator: "\r\n")
        
        connection.send(content: headers.data(using: .utf8), completion: .contentProcessed({ _ in 
            connection.send(content: body, completion: .contentProcessed({ _ in
                connection.cancel()
            }))
        }))
    }
    
    // Helper to get IP
    func getWiFiAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        
        if getifaddrs(&ifaddr) == 0 {
            var ptr = ifaddr
            while ptr != nil {
                defer { ptr = ptr?.pointee.ifa_next }
                
                guard let interface = ptr?.pointee else { continue }
                let addrFamily = interface.ifa_addr.pointee.sa_family
                
                // Check for IPv4 only
                if addrFamily == UInt8(AF_INET) {
                    let name = String(cString: interface.ifa_name)
                    
                    // Ignore loopback
                    if name == "lo0" { continue }
                    
                    // Get IP String
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(interface.ifa_addr, socklen_t(interface.ifa_addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, socklen_t(0), NI_NUMERICHOST)
                    
                    let ip = String(cString: hostname)
                    
                    // Prefer en0 (WiFi), but accept others if not found yet
                    if name == "en0" {
                        address = ip
                        break // Found preferred, stop
                    } else if address == nil {
                        address = ip // Found a candidate
                    }
                }
            }
            freeifaddrs(ifaddr)
        }
        return address
    }
}
