import CryptoKit
import Foundation

public struct AppReleaseInfo: Equatable, Sendable {
    public let version: SemanticVersion
    public let tagName: String
    public let title: String
    public let releaseNotes: String
    public let htmlURL: URL
    public let assetName: String
    public let assetDownloadURL: URL
    public let assetSizeBytes: Int64?
    public let checksumDownloadURL: URL
    public let publishedAt: Date?

    public init(
        version: SemanticVersion,
        tagName: String,
        title: String,
        releaseNotes: String,
        htmlURL: URL,
        assetName: String,
        assetDownloadURL: URL,
        assetSizeBytes: Int64? = nil,
        checksumDownloadURL: URL,
        publishedAt: Date? = nil
    ) {
        self.version = version
        self.tagName = tagName
        self.title = title
        self.releaseNotes = releaseNotes
        self.htmlURL = htmlURL
        self.assetName = assetName
        self.assetDownloadURL = assetDownloadURL
        self.assetSizeBytes = assetSizeBytes
        self.checksumDownloadURL = checksumDownloadURL
        self.publishedAt = publishedAt
    }
}

public enum UpdateCheckResult: Equatable, Sendable {
    case upToDate(currentVersion: SemanticVersion, latestVersion: SemanticVersion)
    case updateAvailable(AppReleaseInfo)
}

public enum UpdateError: Error, Equatable, Sendable, LocalizedError {
    case invalidCurrentVersion(String)
    case rateLimited
    case httpError(statusCode: Int)
    case networkFailure(String)
    case invalidResponse(String)
    case noCompatibleRelease
    case missingAsset(String)
    case untrustedURL(String)
    case checksumEntryMissing(String)
    case checksumMismatch(expected: String, actual: String)
    case unsupportedInstallLocation(String)
    case installationFailed(String)

    public var userMessage: String {
        switch self {
        case .invalidCurrentVersion(let raw):
            "无法解析当前版本号（\(raw)）"
        case .rateLimited:
            "GitHub API 请求达到频率限制，请稍后重试或直接打开 GitHub 发布页"
        case .httpError(let statusCode):
            "检查更新失败（HTTP \(statusCode)）"
        case .networkFailure(let detail):
            "网络请求失败：\(detail)"
        case .invalidResponse(let detail):
            "更新数据解析失败：\(detail)"
        case .noCompatibleRelease:
            "暂未找到可用的正式发行版本"
        case .missingAsset(let detail):
            detail
        case .untrustedURL(let host):
            "已拦截不受信任的下载地址（\(host)）"
        case .checksumEntryMissing(let name):
            "SHA256SUMS.txt 中缺少 \(name) 的校验记录"
        case .checksumMismatch:
            "更新包 SHA-256 完整性校验失败，已中止安装"
        case .unsupportedInstallLocation(let reason):
            reason
        case .installationFailed(let detail):
            "安装更新失败：\(detail)"
        }
    }

    public var errorDescription: String? {
        userMessage
    }
}

public final class GitHubReleaseClient: Sendable {
    public static let defaultRepository = "hinson0/option1"
    public static let defaultReleasesPageURL = URL(string: "https://github.com/hinson0/option1/releases/latest")!

    public let repository: String
    private let transport: any HTTPTransport
    private let timeoutInterval: TimeInterval

    public init(
        repository: String = GitHubReleaseClient.defaultRepository,
        transport: any HTTPTransport = URLSessionTransport(),
        timeoutInterval: TimeInterval = 15
    ) {
        self.repository = repository
        self.transport = transport
        self.timeoutInterval = timeoutInterval
    }

    public var releasesPageURL: URL {
        URL(string: "https://github.com/\(repository)/releases/latest") ?? Self.defaultReleasesPageURL
    }

    public static func isTrustedDownloadURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              url.user == nil,
              url.password == nil,
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            return false
        }
        return host == "github.com"
            || host == "api.github.com"
            || host.hasSuffix(".githubusercontent.com")
    }

    public func checkForUpdate(currentVersion: SemanticVersion) async throws -> UpdateCheckResult {
        guard let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            throw UpdateError.invalidResponse("无效的仓库地址 \(repository)")
        }

        var request = URLRequest(url: url, timeoutInterval: timeoutInterval)
        request.httpMethod = "GET"
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("option1/\(currentVersion.description)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch let error as CancellationError {
            throw error
        } catch {
            throw UpdateError.networkFailure(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw UpdateError.networkFailure("未收到有效 HTTP 响应")
        }

        switch httpResponse.statusCode {
        case 200..<300:
            break
        case 403:
            if httpResponse.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" {
                throw UpdateError.rateLimited
            }
            throw UpdateError.httpError(statusCode: 403)
        case 429:
            throw UpdateError.rateLimited
        case 404:
            throw UpdateError.noCompatibleRelease
        default:
            throw UpdateError.httpError(statusCode: httpResponse.statusCode)
        }

        let release: GitHubReleaseResponse
        do {
            release = try JSONDecoder().decode(GitHubReleaseResponse.self, from: data)
        } catch {
            throw UpdateError.invalidResponse(error.localizedDescription)
        }

        guard !release.draft, !release.prerelease else {
            throw UpdateError.noCompatibleRelease
        }

        guard let remoteVersion = SemanticVersion(release.tagName) else {
            throw UpdateError.invalidResponse("无法解析远端版本号 \(release.tagName)")
        }

        if remoteVersion <= currentVersion {
            return .upToDate(currentVersion: currentVersion, latestVersion: remoteVersion)
        }

        guard let htmlURL = URL(string: release.htmlURL), Self.isTrustedDownloadURL(htmlURL) else {
            throw UpdateError.untrustedURL(release.htmlURL)
        }

        let zipAsset = release.assets.first(where: {
            let lower = $0.name.lowercased()
            return lower.hasSuffix(".zip") && lower.contains("universal")
        }) ?? release.assets.first(where: {
            $0.name.lowercased().hasSuffix(".zip")
        })

        guard let zipAsset else {
            throw UpdateError.missingAsset("最新发行版缺少 macOS 更新包 (.zip)")
        }
        guard let zipURL = URL(string: zipAsset.browserDownloadURL), Self.isTrustedDownloadURL(zipURL) else {
            throw UpdateError.untrustedURL(zipAsset.browserDownloadURL)
        }

        guard let checksumAsset = release.assets.first(where: {
            $0.name.lowercased() == "sha256sums.txt"
        }) else {
            throw UpdateError.missingAsset("最新发行版缺少 SHA256SUMS.txt 校验文件")
        }
        guard let checksumURL = URL(string: checksumAsset.browserDownloadURL), Self.isTrustedDownloadURL(checksumURL) else {
            throw UpdateError.untrustedURL(checksumAsset.browserDownloadURL)
        }

        let publishedDate: Date? = release.publishedAt.flatMap { try? Date($0, strategy: .iso8601) }
        let title = (release.name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? "option1 \(remoteVersion.displayString)"

        let info = AppReleaseInfo(
            version: remoteVersion,
            tagName: release.tagName,
            title: title,
            releaseNotes: (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            htmlURL: htmlURL,
            assetName: zipAsset.name,
            assetDownloadURL: zipURL,
            assetSizeBytes: zipAsset.size,
            checksumDownloadURL: checksumURL,
            publishedAt: publishedDate
        )
        return .updateAvailable(info)
    }

    public func fetchChecksumManifest(from url: URL) async throws -> String {
        guard Self.isTrustedDownloadURL(url) else {
            throw UpdateError.untrustedURL(url.absoluteString)
        }
        var request = URLRequest(url: url, timeoutInterval: timeoutInterval)
        request.httpMethod = "GET"
        request.setValue("option1-updater", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch let error as CancellationError {
            throw error
        } catch {
            throw UpdateError.networkFailure(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw UpdateError.networkFailure("未收到有效 HTTP 响应")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw UpdateError.httpError(statusCode: httpResponse.statusCode)
        }
        guard let manifest = String(data: data, encoding: .utf8) else {
            throw UpdateError.invalidResponse("SHA256SUMS.txt 不是有效的 UTF-8 文本")
        }
        return manifest
    }
}

public enum ChecksumVerifier {
    public static func expectedSHA256(forFileName fileName: String, in manifest: String) -> String? {
        for rawLine in manifest.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }

            guard let splitIndex = line.firstIndex(where: { $0 == " " || $0 == "\t" }) else {
                continue
            }
            let hashPart = String(line[..<splitIndex]).lowercased()
            guard hashPart.count == 64,
                  hashPart.allSatisfy({ ($0 >= "0" && $0 <= "9") || ($0 >= "a" && $0 <= "f") }) else {
                continue
            }

            var namePart = String(line[splitIndex...]).trimmingCharacters(in: .whitespaces)
            if namePart.hasPrefix("*") {
                namePart.removeFirst()
            }
            if namePart.hasPrefix("./") {
                namePart.removeFirst(2)
            }
            let baseName = URL(fileURLWithPath: namePart).lastPathComponent
            if namePart == fileName || baseName == fileName {
                return hashPart
            }
        }
        return nil
    }

    public static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while true {
            guard let chunk = try handle.read(upToCount: 262_144), !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func verifyFile(at url: URL, fileName: String, againstManifest manifest: String) throws {
        guard let expected = expectedSHA256(forFileName: fileName, in: manifest) else {
            throw UpdateError.checksumEntryMissing(fileName)
        }
        let actual: String
        do {
            actual = try sha256Hex(ofFileAt: url)
        } catch {
            throw UpdateError.installationFailed("读取更新包失败：\(error.localizedDescription)")
        }
        guard actual.lowercased() == expected.lowercased() else {
            throw UpdateError.checksumMismatch(expected: expected, actual: actual)
        }
    }
}

private struct GitHubReleaseResponse: Decodable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let draft: Bool
    let prerelease: Bool
    let publishedAt: String?
    let assets: [GitHubReleaseAsset]

    private enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case draft
        case prerelease
        case publishedAt = "published_at"
        case assets
    }
}

private struct GitHubReleaseAsset: Decodable {
    let name: String
    let browserDownloadURL: String
    let size: Int64?

    private enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
    }
}
