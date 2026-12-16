import CryptoKit
import Foundation

/// 선택적 PIN 페어링. **기본 비활성**(이전과 동일하게 같은 Wi-Fi면 누구나 접속).
/// 활성화하면 폰이 PIN 을 1회 입력(`POST /pair` 본문) → 서버가 쿠키(`mp_auth`)를 발급한다. 같은 오리진이라
/// 브라우저가 `/ws` 핸드셰이크에도 쿠키를 자동 첨부 → **웹 클라이언트는 무변경**.
/// 쿠키 값은 맥에만 있는 비밀 키와 PIN 으로 만든 HMAC 이다. 서버를 다시 켜도 같은 값이라 페어링이 유지되고,
/// 비밀 키를 모르는 사람은 100만 개 PIN 마다 쿠키 값을 미리 계산해 대입할 수 없다(PIN 횟수 제한을 우회 못 함).
final class Pairing {
    static let cookieName = "mp_auth"

    private let lock = NSLock()
    /// `attempt` 의 확인→비교→기록을 한 덩어리로 묶는다. 연결마다 다른 스레드에서 돌므로, 묶지 않으면
    /// 동시에 보낸 요청들이 모두 `check` 를 통과한 뒤에야 오답이 기록되어 횟수 제한을 넘길 수 있다.
    private let attemptLock = NSLock()
    private var _enabled: Bool
    private var _pin: String
    private var _token: String
    private let secret: SymmetricKey
    private let defaults: UserDefaults?
    /// PIN 입력 횟수 제한(주소별 잠금 + 전체 상한). 새 PIN 을 만들면 초기화된다.
    let throttle: PinThrottle

    /// PIN 시도 결과
    enum Attempt: Equatable {
        case ok
        case wrong(remaining: Int)
        case locked(retryAfter: Int, global: Bool)
    }

    init(throttle: PinThrottle = PinThrottle()) {
        let d = UserDefaults.standard
        defaults = d
        self.throttle = throttle
        _enabled = d.bool(forKey: "pairingEnabled")
        if let b64 = d.string(forKey: "pairingSecret"), let raw = Data(base64Encoded: b64), raw.count == 32 {
            secret = SymmetricKey(data: raw)
        } else {
            let key = SymmetricKey(size: .bits256)
            secret = key
            d.set(key.withUnsafeBytes { Data($0) }.base64EncodedString(), forKey: "pairingSecret")
        }
        if let saved = d.string(forKey: "pairingPin"), saved.count == 6 {
            _pin = saved
        } else {
            _pin = Pairing.generatePin()
            d.set(_pin, forKey: "pairingPin")
        }
        _token = Pairing.token(for: _pin, secret: secret)
    }

    /// 검사용: 설정 파일(UserDefaults)을 읽거나 쓰지 않는다.
    init(pin: String, enabled: Bool, throttle: PinThrottle = PinThrottle()) {
        defaults = nil
        self.throttle = throttle
        _enabled = enabled
        _pin = pin
        secret = SymmetricKey(size: .bits256)
        _token = Pairing.token(for: pin, secret: secret)
    }

    var enabled: Bool { lock.lock(); defer { lock.unlock() }; return _enabled }
    var pin: String { lock.lock(); defer { lock.unlock() }; return _pin }

    func setEnabled(_ on: Bool) {
        lock.lock(); _enabled = on; lock.unlock()
        defaults?.set(on, forKey: "pairingEnabled")
    }

    func regeneratePin() {
        let p = Pairing.generatePin()
        lock.lock(); _pin = p; _token = Pairing.token(for: p, secret: secret); lock.unlock()
        defaults?.set(p, forKey: "pairingPin")
        throttle.reset()   // 새 PIN 이면 이전 오답 기록은 의미가 없다(전체 잠금도 풀린다)
    }

    /// 6자리 PIN (암호학적 RNG)
    static func generatePin() -> String {
        String(format: "%06d", Int.random(in: 0 ..< 1_000_000))
    }

    private static func token(for pin: String, secret: SymmetricKey) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(("macpilot-pair-v2:" + pin).utf8), using: secret)
        return mac.map { String(format: "%02x", $0) }.joined()
    }

    /// 성공한 PIN 입력 후 쿠키에 넣을 토큰
    func currentToken() -> String { lock.lock(); defer { lock.unlock() }; return _token }

    func verifyPin(_ candidate: String?) -> Bool {
        lock.lock(); let pin = _pin; lock.unlock()
        return Pairing.constantTimeEqual(candidate, pin)
    }

    /// 횟수 제한을 거쳐 PIN 을 확인한다. 잠겨 있으면 PIN 을 비교하지 않는다.
    func attempt(pin candidate: String?, client: String) -> Attempt {
        attemptLock.lock(); defer { attemptLock.unlock() }
        if case let .locked(after, global) = throttle.check(client: client) {
            return .locked(retryAfter: after, global: global)
        }
        if verifyPin(candidate) {
            throttle.recordSuccess(client: client)
            return .ok
        }
        if case let .locked(after, global) = throttle.recordFailure(client: client) {
            return .locked(retryAfter: after, global: global)
        }
        return .wrong(remaining: throttle.remainingTries(client: client))
    }

    /// 요청 인가 여부. **비활성이면 항상 true(개방)** → 하위 호환.
    func isAuthorized(cookieToken: String?) -> Bool {
        lock.lock(); let on = _enabled; let tok = _token; lock.unlock()
        if !on { return true }
        return Pairing.constantTimeEqual(cookieToken, tok)
    }

    static func readCookie(_ header: String?, name: String) -> String? {
        guard let header else { return nil }
        for part in header.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1)
            if kv.count == 2, kv[0].trimmingCharacters(in: .whitespaces) == name {
                return kv[1].trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private static func constantTimeEqual(_ a: String?, _ b: String) -> Bool {
        guard let a else { return false }
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count else { return false }
        var diff: UInt8 = 0
        for i in 0 ..< y.count { diff |= x[i] ^ y[i] }
        return diff == 0
    }

    /// PIN 페이지에 보여줄 안내 문구
    static func message(for attempt: Attempt) -> String? {
        switch attempt {
        case .ok: return nil
        case let .wrong(remaining):
            return remaining > 0
                ? "PIN이 올바르지 않습니다. 잠기기 전까지 \(remaining)번 더 시도할 수 있습니다."
                : "PIN이 올바르지 않습니다."
        case let .locked(after, global):
            let wait = after >= 120 ? "\((after + 59) / 60)분" : "\(after)초"
            return global
                ? "틀린 시도가 너무 많아 모든 기기의 PIN 입력을 잠시 막았습니다. \(wait) 뒤에 다시 시도하거나, Mac 메뉴바에서 새 PIN 을 만드세요."
                : "틀린 시도가 너무 많습니다. \(wait) 뒤에 다시 시도하세요."
        }
    }

    /// 미인증 접속 시 보여줄 자체완결 PIN 입력 페이지(인라인 CSS, 재사용 웹 클라이언트 비의존).
    static func pairPageHTML(message: String?) -> String {
        let err = (message ?? "")
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
        return """
        <!DOCTYPE html>
        <html lang="ko">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <meta name="theme-color" content="#141416">
        <title>MacPilot · 연결</title>
        <style>
          :root { color-scheme: dark; }
          * { box-sizing: border-box; }
          body { margin:0; min-height:100vh; display:flex; align-items:center; justify-content:center;
                 background:#141416; color:#f2f2f4; font:16px/1.5 -apple-system,system-ui,sans-serif; }
          .card { width:min(92vw,360px); background:#1c1c20; border:1px solid #2a2a30; border-radius:18px;
                  padding:28px 24px; box-shadow:0 12px 40px rgba(0,0,0,.4); }
          h1 { margin:0 0 4px; font-size:20px; }
          p { margin:0 0 18px; color:#9a9aa2; font-size:14px; }
          input { width:100%; padding:14px; font-size:24px; letter-spacing:6px; text-align:center;
                  background:#0f0f12; color:#fff; border:1px solid #3a3a42; border-radius:12px; }
          button { width:100%; margin-top:14px; padding:14px; font-size:16px; font-weight:600;
                   background:#85714D; color:#fff; border:0; border-radius:12px; }
          .err { color:#ff7b7b; font-size:13px; margin-top:10px; min-height:18px; text-align:center; }
        </style>
        </head>
        <body>
          <form class="card" action="/pair" method="post" autocomplete="off">
            <h1>MacPilot 연결</h1>
            <p>Mac 메뉴바에 표시된 PIN을 입력하세요.</p>
            <input name="pin" inputmode="numeric" pattern="[0-9]*" maxlength="6" autofocus
                   placeholder="••••••" aria-label="PIN">
            <button type="submit">연결</button>
            <div class="err">\(err)</div>
          </form>
        </body>
        </html>
        """
    }
}
