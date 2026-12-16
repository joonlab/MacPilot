import Foundation

/// WebSocket 핸드셰이크의 `Origin` 검사.
///
/// 브라우저는 WebSocket 을 열 때 항상 그 페이지의 Origin 을 보낸다. 다른 웹 페이지가
/// `ws://<맥 주소>:8765/ws` 로 붙으면 Origin 의 호스트가 Host 헤더의 호스트와 다르므로 막힌다.
/// 웹 클라이언트는 자기를 내려준 주소(`location.host`)로 붙기 때문에 Tailscale IP·MagicDNS 이름·
/// `*.local`·LAN IP 어느 주소로 열어도 두 값이 같아 그대로 통과한다.
///
/// - Origin 이 없으면 허용한다. 브라우저가 아닌 프로그램(명령줄 도구 등)이며, 이런 프로그램은
///   Origin 을 마음대로 적을 수 있어 막아도 의미가 없다.
/// - Origin 이 `null`(파일·샌드박스 iframe 등)이거나 해석이 안 되면 막는다.
/// - 포트는 비교하지 않는다(프록시 앞뒤로 포트가 달라질 수 있어서). 호스트 이름은 대소문자·끝의 점을 무시한다.
enum OriginCheck {
    static func allowsWebSocket(host: String?, origin: String?) -> Bool {
        guard let origin else { return true }
        let o = origin.trimmingCharacters(in: .whitespaces)
        if o.isEmpty { return true }
        if o.lowercased() == "null" { return false }
        guard let originHost = URLComponents(string: o)?.host.map(normalize), !originHost.isEmpty,
              let host, let hostName = hostPart(of: host).map(normalize), !hostName.isEmpty
        else { return false }
        return originHost == hostName
    }

    /// `Host` 헤더에서 포트를 뗀 호스트 부분. `[::1]:8765` 같은 IPv6 표기도 처리한다.
    static func hostPart(of header: String) -> String? {
        let h = header.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("[") {
            guard let close = h.firstIndex(of: "]") else { return nil }
            return String(h[h.index(after: h.startIndex)..<close])
        }
        if let colon = h.lastIndex(of: ":"), h.firstIndex(of: ":") == colon {
            return String(h[..<colon])
        }
        return h
    }

    private static func normalize(_ s: String) -> String {
        var v = s.lowercased()
        if v.hasPrefix("["), v.hasSuffix("]") { v = String(v.dropFirst().dropLast()) }
        while v.hasSuffix(".") { v.removeLast() }
        return v
    }
}
