import Foundation
import WebKit

/// Serves bundled files for `irodori-local://app/<path>`.
///
/// Layout inside the app bundle (kept as folders, not flattened):
///   irodori.html
///   illust/<level>/resize/<name>.png
///   audio/<level>/<name>.mp3
///
/// Audio and video on iOS WebKit request byte ranges, so MP3 responses honour
/// `Range` and answer with 206 Partial Content. Without that, seeking and
/// sometimes playback itself fail inside WKWebView.
final class LocalSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "irodori-local"
    static let host = "app"
    static let startURL = URL(string: "irodori-local://app/irodori.html")!

    private let bundleRoot: URL
    init(bundleRoot: URL = Bundle.main.resourceURL ?? Bundle.main.bundleURL) {
        self.bundleRoot = bundleRoot.standardizedFileURL
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            respond(urlSchemeTask, status: 404, message: "not found")
            return
        }
        guard let fileURL = resolve(url) else {
            respond(urlSchemeTask, status: 404, message: "not found")
            return
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            respond(urlSchemeTask, status: 404, message: "missing")
            return
        }
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            let mime = Self.mimeType(for: fileURL.lastPathComponent)
            let rangeHeader = urlSchemeTask.request.value(forHTTPHeaderField: "Range")

            if let rangeHeader, size > 0, Self.isRangeRequest(rangeHeader) {
                guard let range = Self.parseRange(rangeHeader, fileSize: size) else {
                    respondUnsatisfiable(urlSchemeTask, url: url, size: size)
                    return
                }
                let handle = try FileHandle(forReadingFrom: fileURL)
                defer { try? handle.close() }
                try handle.seek(toOffset: UInt64(range.start))
                let length = Int(range.end - range.start + 1)
                let data = try handle.read(upToCount: length) ?? Data()
                var headers = commonHeaders(mime: mime, length: data.count)
                headers["Content-Range"] = "bytes \(range.start)-\(range.end)/\(size)"
                guard let response = HTTPURLResponse(url: url, statusCode: 206, httpVersion: "HTTP/1.1", headerFields: headers) else {
                    respond(urlSchemeTask, status: 500, message: "response")
                    return
                }
                deliver(urlSchemeTask, response: response, data: data)
            } else {
                let data = try Data(contentsOf: fileURL, options: [.mappedIfSafe])
                let headers = commonHeaders(mime: mime, length: data.count)
                guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
                    respond(urlSchemeTask, status: 500, message: "response")
                    return
                }
                deliver(urlSchemeTask, response: response, data: data)
            }
        } catch {
            respond(urlSchemeTask, status: 500, message: error.localizedDescription)
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        // Responses are produced synchronously in start(), so there is no later callback to cancel.
    }

    private func deliver(_ task: WKURLSchemeTask, response: HTTPURLResponse, data: Data) {
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    /// `irodori-local://app/illust/starter/resize/x.png` -> bundle/illust/starter/resize/x.png
    func resolve(_ url: URL) -> URL? {
        guard url.scheme?.lowercased() == Self.scheme else { return nil }
        let host = (url.host ?? "").lowercased()
        guard host.isEmpty || host == Self.host else { return nil }
        let rawPath = url.path.removingPercentEncoding ?? url.path
        if rawPath.contains("..") || rawPath.contains("\0") { return nil }
        var parts = rawPath.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        if parts.isEmpty { parts = ["irodori.html"] }
        if parts.contains(where: { $0 == "." || $0 == ".." }) { return nil }
        var resolved = bundleRoot
        for component in parts {
            resolved.appendPathComponent(component)
        }
        resolved = resolved.standardizedFileURL
        let rootPath = bundleRoot.path.hasSuffix("/") ? bundleRoot.path : bundleRoot.path + "/"
        guard resolved.path.hasPrefix(rootPath) else { return nil }
        return resolved
    }

    static func mimeType(for fileName: String) -> String {
        let ext = (fileName as NSString).pathExtension.lowercased()
        switch ext {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "webp": return "image/webp"
        case "gif": return "image/gif"
        case "svg": return "image/svg+xml"
        case "mp3": return "audio/mpeg"
        case "m4a": return "audio/mp4"
        case "wav": return "audio/wav"
        case "srt": return "text/plain; charset=utf-8"
        case "txt": return "text/plain; charset=utf-8"
        case "woff2": return "font/woff2"
        default: return "application/octet-stream"
        }
    }

    static func isRangeRequest(_ header: String) -> Bool {
        header.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("bytes=")
    }

    /// Parse `Range: bytes=start-end`, `bytes=start-` or `bytes=-suffix`. Inclusive offsets.
    static func parseRange(_ header: String?, fileSize: Int64) -> (start: Int64, end: Int64)? {
        guard fileSize > 0, let header else { return nil }
        let trimmed = header.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed.hasPrefix("bytes=") else { return nil }
        let spec = String(trimmed.dropFirst(6))
        // Only a single range is supported; multipart ranges fall back by being rejected here.
        if spec.contains(",") { return nil }
        let pieces = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard pieces.count == 2 else { return nil }
        if pieces[0].isEmpty {
            guard let suffix = Int64(pieces[1]), suffix > 0 else { return nil }
            let start = max(0, fileSize - suffix)
            return (start, fileSize - 1)
        }
        guard let start = Int64(pieces[0]), start >= 0, start < fileSize else { return nil }
        let end: Int64
        if pieces[1].isEmpty {
            end = fileSize - 1
        } else if let parsed = Int64(pieces[1]) {
            end = min(parsed, fileSize - 1)
        } else {
            return nil
        }
        guard end >= start else { return nil }
        return (start, end)
    }

    private func commonHeaders(mime: String, length: Int) -> [String: String] {
        [
            "Content-Type": mime,
            "Content-Length": "\(length)",
            "Accept-Ranges": "bytes",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Headers": "Range, Content-Type",
            "Cache-Control": "no-cache"
        ]
    }

    private func respond(_ task: WKURLSchemeTask, status: Int, message: String) {
        let url = task.request.url ?? LocalSchemeHandler.startURL
        let data = Data(message.utf8)
        let headers = [
            "Content-Type": "text/plain; charset=utf-8",
            "Access-Control-Allow-Origin": "*",
            "Content-Length": "\(data.count)"
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else {
            task.didFailWithError(NSError(domain: "irodori-local", code: status))
            return
        }
        deliver(task, response: response, data: data)
    }

    private func respondUnsatisfiable(_ task: WKURLSchemeTask, url: URL, size: Int64) {
        let data = Data("range not satisfiable".utf8)
        let headers = [
            "Content-Type": "text/plain; charset=utf-8",
            "Content-Range": "bytes */\(size)",
            "Accept-Ranges": "bytes",
            "Content-Length": "\(data.count)"
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: 416, httpVersion: "HTTP/1.1", headerFields: headers) else {
            return
        }
        deliver(task, response: response, data: data)
    }
}
