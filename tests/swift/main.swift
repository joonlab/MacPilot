// InboundCommand 의 ping 해석과 pong 응답 검사.
// 실행: tests/swift/run.sh
import Foundation

var failures = 0
func check(_ cond: Bool, _ msg: String) {
    if cond { print("ok   - \(msg)") } else { print("FAIL - \(msg)"); failures += 1 }
}
func decode(_ json: String) -> InboundCommand? {
    try? JSONDecoder().decode(InboundCommand.self, from: Data(json.utf8))
}

if let c = decode(#"{"t":"ping","id":42}"#) {
    check(c.id == 42, "ping 의 id 를 읽는다")
    check(InboundCommand.pongJSON(for: c) == #"{"t":"pong","id":42}"#, "pong 은 같은 id 를 돌려준다")
    if let pong = InboundCommand.pongJSON(for: c),
       let obj = try? JSONSerialization.jsonObject(with: Data(pong.utf8)) as? [String: Any] {
        check(obj["t"] as? String == "pong" && obj["id"] as? Int == 42, "pong 은 올바른 JSON")
    } else { check(false, "pong 은 올바른 JSON") }
} else { check(false, "ping 을 해석한다") }

if let c = decode(#"{"t":"ping"}"#) { check(InboundCommand.pongJSON(for: c) == nil, "id 없는 ping 에는 응답하지 않는다") }
else { check(false, "id 없는 ping 도 해석은 된다") }

if let c = decode(#"{"t":"move","dx":1,"dy":2,"id":7}"#) { check(InboundCommand.pongJSON(for: c) == nil, "ping 이 아닌 명령에는 pong 이 없다") }
else { check(false, "move 를 해석한다") }

check(decode(#"{"t":"ping","id":"x"}"#) == nil, "id 가 숫자가 아니면 해석하지 않는다")

print(failures == 0 ? "all passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
