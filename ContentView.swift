//
//  ContentView.swift
//  stargazer.ios
//
//  Created by Ruhi Donda on 5/19/25.
//

import SwiftUI
import PhotosUI
import UIKit
import Firebase

struct ContentView: View {
    @State private var selectedTab = 0
    
    var body: some View {
        TabView(selection: $selectedTab) {
            // Sky View Tab
            SkyView()
                .tabItem {
                    Label("Sky View", systemImage: "star.fill")
                }
                .tag(0)
            
            // Gallery Tab
            GalleryView()
                .tabItem {
                    Label("Gallery", systemImage: "photo.stack.fill")
                }
                .tag(1)
            
            // Discussions Tab
            DiscussionsView()
                .tabItem {
                    Label("Discussions", systemImage: "bubble.left.and.bubble.right.fill")
                }
                .tag(2)
            
            // Journal Tab
            JournalView()
                .tabItem {
                    Label("Journal", systemImage: "book.fill")
                }
                .tag(3)
        }
    }
}

// Sky View for live camera and star detection
struct SkyView: View {
    @State private var selectedImage: Image?
    @State private var isShowingImagePicker = false
    @State private var isShowingCamera = false
    @State private var selectedItem: PhotosPickerItem?
    @State private var isProcessing = false
    @State private var errorMessage: String?
    @State private var detectedStars: [StarPoint] = []
    @State private var showImagePicker = false
    @State private var imagePickerSource: UIImagePickerController.SourceType = .photoLibrary
    @State private var selectedUIImage: UIImage?
    @State private var selectedStar: StarPoint?
    @State private var showStarInfo = false
    
    // Your AstrometryService instance with your API key
    let astrometryService = AstrometryService(apiKey: "wmvjwgvnxjqenzjf")
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Image display area
                if let image = selectedImage {
                    image
                        .resizable()
                        .scaledToFit()
                        .frame(height: 300)
                        .overlay(
                            StarOverlayView(stars: detectedStars) { star in
                                selectedStar = star
                                showStarInfo = true
                            }
                        )
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 300)
                        .overlay(
                            Text("Point your camera at the night sky")
                                .foregroundColor(.gray)
                        )
                }
                
                // Processing and error states
                if isProcessing {
                    ProgressView("Processing image...")
                }
                if let error = errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .padding()
                }
                
                // Action buttons
                HStack(spacing: 20) {
                    Button(action: {
                        imagePickerSource = .camera
                        showImagePicker = true
                    }) {
                        Label("Take Photo", systemImage: "camera")
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                    
                    Button(action: {
                        imagePickerSource = .photoLibrary
                        showImagePicker = true
                    }) {
                        Label("Choose Photo", systemImage: "photo.on.rectangle")
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                }
                
                // Star Information
                if !detectedStars.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Detected Stars")
                                .font(.headline)
                            ForEach(detectedStars) { star in
                                StarInfoRow(star: star)
                            }
                        }
                        .padding()
                    }
                }
                
                Spacer()
            }
            .padding()
            .navigationTitle("Sky View")
            .onChange(of: selectedItem) { oldValue, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        selectedImage = Image(uiImage: uiImage)
                        await processImage(uiImage)
                    }
                }
            }
            .sheet(isPresented: $showImagePicker) {
                ImagePicker(sourceType: imagePickerSource, selectedImage: $selectedUIImage)
                    .onDisappear {
                        if let uiImage = selectedUIImage {
                            selectedImage = Image(uiImage: uiImage)
                            Task { await processImage(uiImage) }
                        }
                    }
            }
            .sheet(isPresented: $showStarInfo) {
                if let star = selectedStar {
                    VStack(spacing: 16) {
                        Text(star.name)
                            .font(.title)
                            .bold()
                        Text("Constellation: \(star.constellation)")
                        Text("Magnitude: \(String(format: "%.2f", star.magnitude))")
                        Button("Close") {
                            showStarInfo = false
                        }
                    }
                    .padding()
                }
            }
        }
    }
    
    private func processImage(_ image: UIImage) async {
        isProcessing = true
        errorMessage = nil
        detectedStars = []
        do {
            // 1. Upload image to Astrometry.net
            let subid = try await astrometryService.uploadImage(image)
            
            // 2. Poll for job status (Astrometry.net can take a while)
            var jobId: String? = nil
            for _ in 0..<20 { // Try for up to ~20 seconds
                try await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
                let status = try await astrometryService.checkStatus(subid: subid)
                if status.status == "success", let id = status.jobId {
                    jobId = id
                    break
                }
            }
            
            guard let jobId = jobId else {
                errorMessage = "Astrometry.net processing timed out."
                isProcessing = false
                return
            }
            
            // 3. Get results
            let results = try await astrometryService.getResults(jobId: jobId)
            
            // 4. Map results to StarPoint for overlay
            detectedStars = results.stars.map { star in
                StarPoint(
                    x: CGFloat(star.x),
                    y: CGFloat(star.y),
                    name: star.name,
                    magnitude: star.magnitude,
                    constellation: results.constellations.first(where: { $0.stars.contains(where: { $0.name == star.name }) })?.name ?? "Unknown"
                )
            }
        } catch {
            errorMessage = "Failed to process image: \(error.localizedDescription)"
        }
        isProcessing = false
    }
}

// Models
struct StarPoint: Identifiable {
    let id = UUID()
    let x: CGFloat
    let y: CGFloat
    let name: String
    let magnitude: Double
    let constellation: String
}

// Views
struct StarOverlayView: View {
    let stars: [StarPoint]
    var onStarTap: ((StarPoint) -> Void)? = nil
    
    var body: some View {
        GeometryReader { geometry in
            ForEach(stars) { star in
                Circle()
                    .fill(Color.yellow)
                    .frame(width: 16, height: 16)
                    .position(x: star.x * geometry.size.width,
                              y: star.y * geometry.size.height)
                    .onTapGesture {
                        onStarTap?(star)
                    }
            }
        }
    }
}

struct StarInfoRow: View {
    let star: StarPoint
    
    var body: some View {
        VStack(alignment: .leading) {
            Text(star.name)
                .font(.headline)
            Text("Constellation: \(star.constellation)")
                .font(.subheadline)
            Text("Magnitude: \(String(format: "%.2f", star.magnitude))")
                .font(.subheadline)
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }
}

// Placeholder Views
struct GalleryView: View {
    var body: some View {
        NavigationView {
            Text("Gallery View - Coming Soon")
                .navigationTitle("Gallery")
        }
    }
}

struct DiscussionsView: View {
    @State private var userId: String? = nil //state variable to hold user id
    @State private var authError: Error? = nil //state var for potential errors
    var body: some View {
        NavigationView {
            VStack {
                Text("Discussions View")
                    .navigationTitle("Discussions")
                if let userId = userId {
                    Text("Signed in anonymously with User Id: \(userId)")
                        .font(.caption)
                        .padding()
                
                } else if let error = authError {
                    Text("Authentification Error: \(error.localizedDescription)")
                        .foregroundColor(.red)
                        .padding()
                }
                //placeholder content for discuccions - wil replace later
                Spacer()
                Text("Discussion posts will appear here.")
                Spacer()
            }
            .task {
                await authenticateAnonymously()
            }
            
        }
    }
    private func authenticateAnonymously() async {
        if let currentUser = Auth.auth().currentUser {
            print("Already signed in with UID \(currentUser.uid)")
            userId = currentUser.uid
            return 
        }
        do {
            let result = try await Auth.auth().signInAnonymously()
            print("Anonymous sign-in succesful for UID: \(result.user.uid)")
            userId = result.user.uid
            authError = nil
        } catch {
            print("Anonymous sign-in failed \(error)")
            authError = error
            userId = nil
        }
    }
}

struct JournalView: View {
    var body: some View {
        NavigationView {
            Text("Journal View - Coming Soon")
                .navigationTitle("Journal")
        }
    }
}

#Preview {
    ContentView()
        
}

