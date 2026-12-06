import Foundation
import UIKit

enum LensLoadResult: Equatable {
    case redirectURL(URL, cookies: [HTTPCookie] = [])
    case inlineHTML(baseURL: URL, html: String, cookies: [HTTPCookie] = [])
}

enum LensUploadError: LocalizedError {
    case invalidImage
    case uploadFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "Gagal memproses gambar hasil crop."
        case .uploadFailed(let detail):
            return "Gagal mengunggah ke Google Lens (\(detail))"
        }
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        // Capture 302/303 Location manually without auto-following
        completionHandler(nil)
    }
}

final class LensUploader {
    static let shared = LensUploader()

    static let mobileUserAgent =
        "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36"

    private let noRedirectDelegate = NoRedirectDelegate()
    private lazy var directSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 35
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        return URLSession(configuration: config, delegate: noRedirectDelegate, delegateQueue: nil)
    }()

    private lazy var standardSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config)
    }()

    /// 3-layer upload ported from FloatingLensApp Android:
    /// 1. POST https://lens.google.com/v3/upload (direct Google edge, with 1 retry)
    /// 2. POST https://lens.google.com/upload (legacy direct upload)
    /// 3. POST https://tmpfiles.org/api/v1/upload -> lens.google.com/uploadbyurl
    func uploadToGoogleLens(
        image: UIImage,
        viewportWidth: Int = 390,
        viewportHeight: Int = 844
    ) async throws -> LensLoadResult {
        guard let jpegData = image.jpegData(compressionQuality: 0.86) else {
            throw LensUploadError.invalidImage
        }

        var errors: [String] = []
        let timestamp = Int(Date().timeIntervalSince1970 * 1000)

        // Layer 1: Direct Google Lens v3 upload (2 attempts)
        for attempt in 1...2 {
            do {
                let endpoint = "https://lens.google.com/v3/upload?hl=id&re=df&st=\(timestamp)&vpw=\(viewportWidth)&vph=\(viewportHeight)"
                return try await postDirectToGoogleLens(endpoint: endpoint, imageData: jpegData)
            } catch {
                if attempt == 1 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                } else {
                    errors.append("Lens v3: \(error.localizedDescription)")
                }
            }
        }

        // Layer 2: Direct Google Lens v1 upload
        do {
            let endpoint = "https://lens.google.com/upload?ep=ccm&s=&st=\(timestamp)"
            return try await postDirectToGoogleLens(endpoint: endpoint, imageData: jpegData)
        } catch {
            errors.append("Lens v1: \(error.localizedDescription)")
        }

        // Layer 3: Fallback via tmpfiles.org -> uploadbyurl
        do {
            let directURL = try await uploadToTmpFiles(imageData: jpegData)
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: "&=?+/")
            let encoded = directURL.addingPercentEncoding(withAllowedCharacters: allowed) ?? directURL
            if let lensURL = URL(string: "https://lens.google.com/uploadbyurl?url=\(encoded)") {
                let storedCookies = directSession.configuration.httpCookieStorage?.cookies ?? []
                return .redirectURL(lensURL, cookies: storedCookies)
            }
            throw LensUploadError.uploadFailed("URL fallback tidak valid")
        } catch {
            errors.append("TmpFiles: \(error.localizedDescription)")
        }

        throw LensUploadError.uploadFailed(errors.joined(separator: "; "))
    }

    private func postDirectToGoogleLens(endpoint: String, imageData: Data) async throws -> LensLoadResult {
        guard let url = URL(string: endpoint) else {
            throw LensUploadError.uploadFailed("Endpoint tidak valid")
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.mobileUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("id-ID,id;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")
        request.setValue("https://lens.google.com", forHTTPHeaderField: "Origin")
        request.setValue("https://lens.google.com/", forHTTPHeaderField: "Referer")
        request.httpBody = buildMultipartBody(
            boundary: boundary,
            fieldName: "encoded_image",
            fileName: "capture.jpg",
            mimeType: "image/jpeg",
            data: imageData
        )

        let (data, response) = try await directSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw LensUploadError.uploadFailed("Response bukan HTTP")
        }

        let cookies = collectCookies(from: http, fallbackURL: url)

        // Handle 302 / 303 redirect from Google Lens
        if (300...399).contains(http.statusCode),
           let location = http.value(forHTTPHeaderField: "Location")?.trimmingCharacters(in: .whitespacesAndNewlines),
           !location.isEmpty {
            let resolvedString = location.hasPrefix("http") ? location : "https://lens.google.com\(location)"
            if let resolvedURL = URL(string: resolvedString) {
                return .redirectURL(resolvedURL, cookies: cookies)
            }
        }

        let bodyText = String(data: data, encoding: .utf8) ?? ""
        if (200...299).contains(http.statusCode), !bodyText.isEmpty {
            if let metaRedirect = extractMetaRedirectURL(from: bodyText),
               let redirectURL = URL(string: metaRedirect) {
                return .redirectURL(redirectURL, cookies: cookies)
            }
            if let base = URL(string: "https://lens.google.com/") {
                return .inlineHTML(baseURL: base, html: bodyText, cookies: cookies)
            }
        }

        throw LensUploadError.uploadFailed("HTTP \(http.statusCode)")
    }

    private func collectCookies(from http: HTTPURLResponse, fallbackURL: URL) -> [HTTPCookie] {
        let responseURL = http.url ?? fallbackURL
        var headerFields: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            if let keyString = key as? String, let valueString = value as? String {
                headerFields[keyString] = valueString
            }
        }

        let responseCookies = HTTPCookie.cookies(withResponseHeaderFields: headerFields, for: responseURL)
        let storedCookies = directSession.configuration.httpCookieStorage?.cookies ?? []

        // Merge stored cookies first, then override with freshest response cookies
        var mergedByKey: [String: HTTPCookie] = [:]
        for cookie in storedCookies + responseCookies {
            let key = "\(cookie.domain)|\(cookie.path)|\(cookie.name)"
            mergedByKey[key] = cookie
        }
        return Array(mergedByKey.values)
    }

    private func uploadToTmpFiles(imageData: Data) async throws -> String {
        guard let url = URL(string: "https://tmpfiles.org/api/v1/upload") else {
            throw LensUploadError.uploadFailed("URL TmpFiles tidak valid")
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.mobileUserAgent, forHTTPHeaderField: "User-Agent")
        request.httpBody = buildMultipartBody(
            boundary: boundary,
            fieldName: "file",
            fileName: "capture.jpg",
            mimeType: "image/jpeg",
            data: imageData
        )

        let (data, response) = try await standardSession.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw LensUploadError.uploadFailed("HTTP \(code)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let pageURL = dataDict["url"] as? String,
              pageURL.hasPrefix("http") else {
            throw LensUploadError.uploadFailed("Response TmpFiles tidak valid")
        }

        return pageURL
            .replacingOccurrences(of: "https://tmpfiles.org/", with: "https://tmpfiles.org/dl/")
            .replacingOccurrences(of: "http://tmpfiles.org/", with: "https://tmpfiles.org/dl/")
    }

    private func buildMultipartBody(
        boundary: String,
        fieldName: String,
        fileName: String,
        mimeType: String,
        data: Data
    ) -> Data {
        var body = Data()
        let lineBreak = "\r\n"

        body.append("--\(boundary)\(lineBreak)".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(fileName)\"\(lineBreak)".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\(lineBreak)\(lineBreak)".data(using: .utf8)!)
        body.append(data)
        body.append("\(lineBreak)--\(boundary)--\(lineBreak)".data(using: .utf8)!)
        return body
    }

    private func extractMetaRedirectURL(from html: String) -> String? {
        let pattern = #"URL=([^"'\s>]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              match.numberOfRanges > 1,
              let urlRange = Range(match.range(at: 1), in: html) else {
            return nil
        }
        let raw = String(html[urlRange]).replacingOccurrences(of: "&amp;", with: "&")
        return raw.hasPrefix("http") ? raw : nil
    }
}
