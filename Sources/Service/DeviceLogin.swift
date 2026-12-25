import Foundation

/// 코드 로그인(OAuth 기기 코드 방식, RFC 8628).
///
/// 앱은 짧은 코드를 받아 보여주기만 하고, 로그인은 브라우저에서 한다. 앱 안에 웹뷰를 띄우지
/// 않으므로 빈 화면에서 멈추는 문제가 없고, 비밀번호가 앱을 거치지 않는다.
/// 브라우저가 안 되는 기기라면 **다른 기기에서** 코드를 입력해도 된다.
struct DeviceCode: Decodable, Equatable {
    let userCode: String
    let deviceCode: String
    let verificationURI: String
    let interval: Int
    let expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case userCode = "user_code", deviceCode = "device_code"
        case verificationURI = "verification_uri", interval, expiresIn = "expires_in"
    }

    /// 코드가 미리 채워진 주소. microsoft.com/link 는 `otc` 를 그대로 넘겨받는다(실측 2026-12-25).
    var browserURL: URL? {
        var comps = URLComponents(string: verificationURI)
        comps?.queryItems = [.init(name: "otc", value: userCode)]
        return comps?.url
    }

    /// 다른 기기에서 직접 칠 주소. "https://www." 은 읽기만 어렵게 한다.
    var typedAddress: String {
        verificationURI
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "www.", with: "")
    }
}

/// 승인을 기다리는 동안 서버가 돌려주는 "오류"의 뜻. 대부분은 오류가 아니라 **아직**이다.
enum DevicePoll: Equatable {
    case pending, slowDown, declined, expired
    case failed(String)

    static func classify(status: Int, json: [String: Any]?) -> DevicePoll {
        switch json?["error"] as? String {
        case "authorization_pending": return .pending
        case "slow_down": return .slowDown
        case "authorization_declined", "access_denied": return .declined
        // live.com 은 다 쓴 코드나 지난 코드를 invalid_grant 로도 돌려준다.
        case "expired_token", "code_expired", "invalid_grant": return .expired
        case let error?:
            return .failed(json?["error_description"] as? String ?? error)
        case nil:
            // 본문에 사유가 없는 5xx·429 는 서버 쪽 일시 장애다. 코드는 살아 있으니 계속 기다린다.
            return status >= 500 || status == 429 ? .pending : .failed("HTTP \(status)")
        }
    }
}

/// 승인 뒤에 거치는 단계. 화면에 그대로 순서대로 보여준다.
enum LoginStep: Int, CaseIterable {
    case microsoft, xbox, minecraft, profile
}

/// 로그인 화면이 그리는 상태.
enum LoginPhase: Equatable {
    case requestingCode
    case waiting(DeviceCode, deadline: Date)
    case signingIn(LoginStep)
    case done(username: String)
    case failed(String)
}
