//
//  AstrometryService.swift
//  stargazer.ios
//
//  Created by Ruhi Donda on 5/19/25.
//
import Foundation
import UIKit

class AstrometryService {
    private let apiKey: String
    private let baseURL = "https://nova.astrometry.net/api/"
    
    
    init(apiKey: String) {
        self.apiKey = apiKey
    }
    
    // Upload an image to Astrometry.net
    func uploadImage(_ image: UIImage) async throws -> String {
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            throw AstrometryError.imageConversionFailed
        }
        
        let boundary = UUID().uuidString
        var request = URLRequest(url: URL(string: baseURL + "upload")!)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"request-json\"\r\n\r\n".data(using: .utf8)!)
        body.append("{\"apikey\": \"\(apiKey)\"}\r\n".data(using: .utf8)!)
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"image.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(imageData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        
        request.httpBody = body
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(AstrometryResponse.self, from: data)
        
        return response.subid
    }
    
    // Check the status of an uploaded image
    func checkStatus(subid: String) async throws -> AstrometryStatus {
        let url = URL(string: baseURL + "jobs/\(subid)")!
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(AstrometryStatus.self, from: data)
    }
    
    // Get the results of a processed image
    func getResults(jobId: String) async throws -> AstrometryResults {
        let url = URL(string: baseURL + "jobs/\(jobId)/results")!
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(AstrometryResults.self, from: data)
    }
}

// Models for Astrometry.net API responses
struct AstrometryResponse: Codable {
    let subid: String
}

struct AstrometryStatus: Codable {
    let status: String
    let jobId: String?
    
    enum CodingKeys: String, CodingKey {
        case status
        case jobId = "job_id"
    }
}

struct AstrometryResults: Codable {
    let stars: [Star]
    let constellations: [Constellation]
}

struct Star: Codable {
    let name: String
    let x: Double
    let y: Double
    let magnitude: Double
}

struct Constellation: Codable {
    let name: String
    let stars: [Star]
}

enum AstrometryError: Error {
    case imageConversionFailed
    case apiError(String)
}
