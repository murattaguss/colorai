import Foundation
import UIKit

/// Optional networking client for the FastAPI backend in `backend/main.py`. This path is
/// never invoked unless the caller has already confirmed an active entitlement (see
/// `PuzzleGenerationService`) — every call here consumes compute the developer pays for,
/// so it must never run implicitly as a "free preview".
public actor BackendAPIClient {
    public enum ClientError: Error, LocalizedError {
        case invalidImageData
        case invalidServerResponse
        case serverError(statusCode: Int, message: String?)

        public var errorDescription: String? {
            switch self {
            case .invalidImageData:
                return "The photo could not be encoded for upload."
            case .invalidServerResponse:
                return "The puzzle generation server returned an unexpected response."
            case .serverError(let statusCode, let message):
                return message ?? "The puzzle generation server returned an error (\(statusCode))."
            }
        }
    }

    private let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL, session: URLSession = URLSession(configuration: .ephemeral)) {
        self.baseURL = baseURL
        self.session = session
    }

    public func generatePuzzle(from image: UIImage, colorCount: Int = 12) async throws -> PuzzleDTO {
        guard let jpegData = image.jpegData(compressionQuality: 0.92) else {
            throw ClientError.invalidImageData
        }

        let endpoint = baseURL.appendingPathComponent("generate-puzzle")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60

        let boundary = "ColorAI-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = multipartBody(boundary: boundary, colorCount: colorCount, jpegData: jpegData)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ClientError.invalidServerResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw ClientError.serverError(statusCode: httpResponse.statusCode, message: String(data: data, encoding: .utf8))
        }

        do {
            return try JSONDecoder().decode(PuzzleDTO.self, from: data)
        } catch {
            throw ClientError.invalidServerResponse
        }
    }

    private func multipartBody(boundary: String, colorCount: Int, jpegData: Data) -> Data {
        var body = Data()

        func appendField(name: String, value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        appendField(name: "color_count", value: String(colorCount))

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"image\"; filename=\"photo.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(jpegData)
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        return body
    }
}
