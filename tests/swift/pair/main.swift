// PIN 페어링 보강 검사: 횟수 제한(PinThrottle), Pairing.attempt.
// 실행: tests/swift/run.sh
import CryptoKit
import Foundation

var failures = 0
func check(_ cond: Bool, _ msg: String) {
    if cond { print("ok   - \(msg)") } else { print("FAIL - \(msg)"); failures += 1 }
}

/// 손으로 돌리는 시계
final class FakeClock {
    var t = Date(timeIntervalSince1970: 1_000_000)
    func advance(_ s: TimeInterval) { t = t.addingTimeInterval(s) }
}

// MARK: - 주소별 잠금

do {
    let clock = FakeClock()
    let th = PinThrottle(now: { clock.t })
    for i in 1...4 {
        check(th.recordFailure(client: "a") == .allowed, "\(i)번째 오답까지는 잠기지 않는다")
    }
    check(th.remainingTries(client: "a") == 1, "4번 틀리면 1번 남는다")
    check(th.recordFailure(client: "a") == .locked(retryAfter: 30, global: false), "5번째 오답에서 30초 잠긴다")
    check(th.check(client: "a") == .locked(retryAfter: 30, global: false), "잠긴 동안 check 도 막는다")
    check(th.check(client: "b") == .allowed, "다른 주소는 영향이 없다")
    clock.advance(29)
    check(th.check(client: "a") == .locked(retryAfter: 1, global: false), "29초 뒤에도 아직 잠겨 있다")
    clock.advance(1)
    check(th.check(client: "a") == .allowed, "30초가 지나면 풀린다")
    check(th.recordFailure(client: "a") == .locked(retryAfter: 60, global: false), "풀린 뒤 또 틀리면 60초(두 배)")
    clock.advance(60)
    check(th.recordFailure(client: "a") == .locked(retryAfter: 120, global: false), "그다음은 120초")
    for _ in 0..<10 { clock.advance(15 * 60); th.recordFailure(client: "a") }
    check(th.check(client: "a") == .locked(retryAfter: 15 * 60, global: false), "잠금 시간은 15분을 넘지 않는다")
    clock.advance(15 * 60)
    th.recordSuccess(client: "a")
    check(th.remainingTries(client: "a") == 5, "맞히면 그 주소의 기록이 지워진다")
    check(th.recordFailure(client: "a") == .allowed, "맞힌 뒤 첫 오답은 다시 무료")
}

// MARK: - 전체 상한

do {
    let clock = FakeClock()
    var cfg = PinThrottle.Config()
    cfg.globalMaxFailures = 30
    cfg.globalWindow = 3600
    let th = PinThrottle(config: cfg, now: { clock.t })
    // 주소를 바꿔 가며 주소당 4번씩만 틀린다(주소별 잠금은 안 걸림)
    var last: PinThrottle.Decision = .allowed
    for i in 0..<30 {
        last = th.recordFailure(client: "host-\(i / 4)")
        clock.advance(10)
    }
    if case .locked(_, true) = last { check(true, "모든 주소 합산 30번째 오답에서 전체가 잠긴다") }
    else { check(false, "모든 주소 합산 30번째 오답에서 전체가 잠긴다") }
    if case .locked(_, true) = th.check(client: "새 주소") { check(true, "처음 보는 주소도 전체 잠금에 걸린다") }
    else { check(false, "처음 보는 주소도 전체 잠금에 걸린다") }
    // 첫 오답은 300초 전. 3600초 창에서 빠지려면 3300초가 더 필요하다.
    if case let .locked(after, true) = th.check(client: "새 주소") { check(after == 3300, "가장 오래된 오답이 창 밖으로 나갈 때까지 기다린다(\(after)초)") }
    clock.advance(3300)
    check(th.check(client: "새 주소") == .allowed, "창이 지나면 다시 받는다")
    th.reset()
    check(th.remainingTries(client: "host-0") == 5, "reset 은 모든 기록을 지운다")
}

// MARK: - 추적 주소 수 상한

do {
    let clock = FakeClock()
    var cfg = PinThrottle.Config()
    cfg.maxTrackedClients = 8
    cfg.globalMaxFailures = 10_000
    let th = PinThrottle(config: cfg, now: { clock.t })
    for _ in 0..<8 { th.recordFailure(client: "locked-one") }   // 240초 잠금
    for i in 0..<50 { clock.advance(1); th.recordFailure(client: "spray-\(i)") }
    if case .locked = th.check(client: "locked-one") { check(true, "주소를 많이 바꿔도 잠긴 주소의 기록은 지워지지 않는다") }
    else { check(false, "주소를 많이 바꿔도 잠긴 주소의 기록은 지워지지 않는다") }
}

// MARK: - Pairing.attempt

do {
    let clock = FakeClock()
    let p = Pairing(pin: "123456", enabled: true, throttle: PinThrottle(now: { clock.t }))
    check(p.attempt(pin: "000000", client: "x") == .wrong(remaining: 4), "틀리면 남은 횟수를 알려 준다")
    for _ in 0..<3 { _ = p.attempt(pin: "000000", client: "x") }
    check(p.attempt(pin: "000000", client: "x") == .locked(retryAfter: 30, global: false), "5번째 오답에서 잠긴다")
    check(p.attempt(pin: "123456", client: "x") == .locked(retryAfter: 30, global: false), "잠긴 동안에는 맞는 PIN 도 받지 않는다")
    check(p.attempt(pin: "123456", client: "y") == .ok, "다른 주소는 맞는 PIN 으로 들어간다")
    clock.advance(30)
    check(p.attempt(pin: "123456", client: "x") == .ok, "잠금이 풀리면 맞는 PIN 으로 들어간다")
    check(p.attempt(pin: nil, client: "z") == .wrong(remaining: 4), "PIN 이 없으면 오답으로 센다")
    check(Pairing.message(for: .locked(retryAfter: 600, global: true))?.contains("10분") == true, "긴 잠금은 분 단위로 안내한다")
}

// MARK: - 동시에 들어온 시도

do {
    // 연결마다 다른 스레드에서 attempt 가 돈다. 동시에 보낸 오답들도 주소별 5번 안에서 막혀야 한다
    let p = Pairing(pin: "123456", enabled: true)
    let results = NSLock()
    var wrong = 0, locked = 0
    DispatchQueue.concurrentPerform(iterations: 400) { _ in
        let r = p.attempt(pin: "000000", client: "burst")
        results.lock()
        if case .wrong = r { wrong += 1 } else if case .locked = r { locked += 1 }
        results.unlock()
    }
    check(wrong == 4 && locked == 396, "동시에 400번 틀려도 PIN 을 비교한 오답은 4번, 5번째부터 잠긴다 (wrong=\(wrong))")
    let q = Pairing(pin: "123456", enabled: true)
    var compared = 0
    DispatchQueue.concurrentPerform(iterations: 400) { i in
        if case .wrong = q.attempt(pin: "000000", client: "c\(i)") { results.lock(); compared += 1; results.unlock() }
    }
    check(compared <= 30, "주소를 바꿔 동시에 보내도 전체 상한 30번을 넘지 않는다 (compared=\(compared))")
}

// MARK: - 쿠키 값

do {
    let a = Pairing(pin: "123456", enabled: true)
    let b = Pairing(pin: "123456", enabled: true)
    check(a.currentToken().count == 64, "쿠키 값은 64자리 16진수")
    check(a.currentToken() != b.currentToken(), "같은 PIN 이라도 비밀 키가 다르면 쿠키 값이 다르다")
    let pinOnly = SHA256.hash(data: Data("macpilot-pair-v1:123456".utf8)).map { String(format: "%02x", $0) }.joined()
    check(a.currentToken() != pinOnly, "PIN 만으로 계산한 예전 방식 값과 다르다")
    check(a.isAuthorized(cookieToken: a.currentToken()), "발급한 쿠키는 통과한다")
    check(!a.isAuthorized(cookieToken: pinOnly), "PIN 만으로 계산한 값은 통과하지 못한다")
    let before = a.currentToken()
    a.regeneratePin()
    check(!a.isAuthorized(cookieToken: before), "새 PIN 을 만들면 예전 쿠키는 무효")
}

// MARK: - POST /pair 본문 해석


do {
    func body(_ s: String) -> Data { Data(s.utf8) }
    check(PairForm.pin(fromBody: body("pin=123456")) == "123456", "pin=… 을 읽는다")
    check(PairForm.pin(fromBody: body("x=1&pin=654321&y=2")) == "654321", "다른 칸 사이에서도 읽는다")
    check(PairForm.pin(fromBody: body("pin=%31%32%33%34%35%36")) == "123456", "퍼센트 인코딩을 푼다")
    check(PairForm.pin(fromBody: body("pin=+123456+")) == "123456", "+ 는 공백으로 보고 앞뒤 공백을 지운다")
    check(PairForm.pin(fromBody: body("pin=")) == "", "빈 값은 빈 문자열")
    check(PairForm.pin(fromBody: body("pinx=123456")) == nil, "이름이 다르면 읽지 않는다")
    check(PairForm.pin(fromBody: Data()) == nil, "빈 본문은 nil")
    check(PairForm.pin(fromBody: Data([0xff, 0xfe])) == nil, "UTF-8 이 아니면 nil")
    check(Pairing.pairPageHTML(message: nil).contains(#"method="post""#), "PIN 페이지는 POST 로 보낸다")
    check(!Pairing.pairPageHTML(message: nil).contains(#"method="get""#), "PIN 페이지는 GET 으로 보내지 않는다")
    check(Pairing.pairPageHTML(message: "<b>").contains("&lt;b>"), "안내 문구의 < 는 이스케이프한다")
}

print(failures == 0 ? "all passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
