// WebSocket Origin 검사(OriginCheck).
// 실행: tests/swift/run.sh
import Foundation

var failures = 0
func check(_ cond: Bool, _ msg: String) {
    if cond { print("ok   - \(msg)") } else { print("FAIL - \(msg)"); failures += 1 }
}
func allows(_ host: String?, _ origin: String?) -> Bool { OriginCheck.allowsWebSocket(host: host, origin: origin) }

// 헬퍼가 내려준 페이지: 어떤 주소로 열어도 Host 와 Origin 의 호스트가 같다
check(allows("my-mac.local:8765", "http://my-mac.local:8765"), "*.local 이름")
check(allows("192.168.0.10:8765", "http://192.168.0.10:8765"), "LAN IP")
check(allows("100.64.0.1:8765", "http://100.64.0.1:8765"), "Tailscale IP")
check(allows("my-mac:8765", "http://my-mac:8765"), "MagicDNS 짧은 이름")
check(allows("my-mac.example-tailnet.ts.net:8765", "http://my-mac.example-tailnet.ts.net:8765"), "MagicDNS 긴 이름")
check(allows("my-mac.example-tailnet.ts.net", "https://my-mac.example-tailnet.ts.net"), "포트 없는 https 프록시 뒤")
check(allows("localhost:8765", "http://localhost:8765"), "localhost")
check(allows("[::1]:8765", "http://[::1]:8765"), "IPv6 주소")
check(allows("My-Mac.Local:8765", "http://my-mac.local.:8765"), "대소문자·끝의 점은 무시")
check(allows("my-mac.local:8765", "http://my-mac.local:9000"), "포트는 비교하지 않는다")

// 다른 페이지가 붙으려는 경우
check(!allows("192.168.0.10:8765", "https://evil.example"), "다른 사이트의 페이지는 막는다")
check(!allows("my-mac.local:8765", "http://my-mac.local.evil.example"), "앞부분만 같은 이름은 막는다")
check(!allows("localhost:8765", "http://127.0.0.1:8765"), "이름과 IP 가 달라도 막는다(같은 페이지라면 같은 값이다)")
check(!allows("192.168.0.10:8765", "null"), "Origin 이 null 이면 막는다")
check(!allows(nil, "http://192.168.0.10:8765"), "Host 가 없으면 막는다")
check(!allows("192.168.0.10:8765", "not a url"), "Origin 을 해석할 수 없으면 막는다")

// 브라우저가 아닌 프로그램
check(allows("192.168.0.10:8765", nil), "Origin 이 없으면(브라우저 아님) 허용")

// Host 헤더 해석
check(OriginCheck.hostPart(of: "a.local:8765") == "a.local", "포트를 뗀다")
check(OriginCheck.hostPart(of: "a.local") == "a.local", "포트가 없어도 된다")
check(OriginCheck.hostPart(of: "[fe80::1]:8765") == "fe80::1", "대괄호 IPv6")

print(failures == 0 ? "all passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
