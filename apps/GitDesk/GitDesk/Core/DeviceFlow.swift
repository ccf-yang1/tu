import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// OAuth Device Flow：不需要 client secret，也不需要回调地址。
/// 注意：GitHub 的 OAuth App 必须勾选 "Enable Device Flow"，否则这里会返回 404/错误。
enum DeviceFlow {
    static let scope = "repo read:user"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    static func start(clientID: String) async throws -> DeviceCode {
        var req = URLRequest(url: URL(string: "https://github.com/login/device/code")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = form([
            "client_id": clientID,
            "scope": scope,
        ])

        let data = try await perform(req)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DeviceFlowError.other("GitHub 没有返回设备码")
        }
        if let error = obj["error"] as? String {
            throw DeviceFlowError.other(describe(error))
        }
        guard let deviceCode = obj["device_code"] as? String,
              let userCode = obj["user_code"] as? String,
              let uri = obj["verification_uri"] as? String else {
            throw DeviceFlowError.other("设备码格式不对")
        }
        return DeviceCode(deviceCode: deviceCode,
                          userCode: userCode,
                          verificationURI: uri,
                          expiresIn: obj["expires_in"] as? Int ?? 900,
                          interval: obj["interval"] as? Int ?? 5)
    }

    /// 轮询一次。等待中会抛 .pending，调用方 sleep 后重试。
    static func poll(clientID: String, deviceCode: String) async throws -> String {
        var req = URLRequest(url: URL(string: "https://github.com/login/oauth/access_token")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = form([
            "client_id": clientID,
            "device_code": deviceCode,
            "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
        ])

        let data = try await perform(req)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DeviceFlowError.other("无法解析授权结果")
        }
        if let token = obj["access_token"] as? String { return token }

        let error = (obj["error"] as? String) ?? ""
        switch error {
        case "authorization_pending":
            throw DeviceFlowError.pending
        case "slow_down":
            let interval = (obj["interval"] as? Int) ?? 10
            throw DeviceFlowError.slowDown(interval)
        case "expired_token":
            throw DeviceFlowError.expired
        case "access_denied":
            throw DeviceFlowError.denied
        default:
            throw DeviceFlowError.other(describe(error))
        }
    }

    private static func describe(_ code: String) -> String {
        switch code {
        case "device_flow_disabled":
            return "这个 OAuth App 没有开启 Device Flow，去它的设置里勾上"
        case "incorrect_client_credentials":
            return "Client ID 不对，检查一下"
        case "unsupported_grant_type":
            return "授权类型不被支持"
        default:
            return "GitHub 返回错误：\(code.isEmpty ? "未知" : code)"
        }
    }

    private static func form(_ fields: [String: String]) -> Data {
        var comps = URLComponents()
        comps.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        return Data((comps.percentEncodedQuery ?? "").utf8)
    }

    private static func perform(_ req: URLRequest) async throws -> Data {
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw DeviceFlowError.other("没有收到响应")
            }
            guard (200..<300).contains(http.statusCode) else {
                throw DeviceFlowError.other("GitHub 返回 \(http.statusCode)，检查 Client ID 是否正确")
            }
            return data
        } catch let error as DeviceFlowError {
            throw error
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet: throw DeviceFlowError.other("设备没有联网")
            case .timedOut: throw DeviceFlowError.other("连接 github.com 超时")
            default: throw DeviceFlowError.other(error.localizedDescription)
            }
        }
    }
}
