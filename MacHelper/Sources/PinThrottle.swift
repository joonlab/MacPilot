import Foundation

/// PIN 입력 횟수 제한. 클라이언트 주소별 잠금과 전체(모든 주소 합산) 상한을 함께 건다.
///
/// - 주소별: 틀린 횟수가 `freeFailures`(기본 5)에 이르면 그 주소를 `baseLock`(30초) 동안 막는다.
///   잠금이 풀린 뒤 또 틀리면 잠금 시간이 두 배씩 늘어난다(30초, 1분, 2분, … 최대 `maxLock`).
///   맞히면 그 주소의 기록을 지운다.
/// - 전체: 최근 `globalWindow`(1시간) 동안 모든 주소의 오답이 `globalMaxFailures`(30)에 이르면,
///   가장 오래된 오답이 창 밖으로 나갈 때까지 **모든 주소**의 PIN 입력을 받지 않는다.
///   주소를 바꿔 가며 시도하는 경우를 막는다. 6자리 PIN(100만 가지)을 시간당 30번씩 맞히려면 평균 1만 6천 시간 이상 걸린다.
/// - 잠긴 동안에는 PIN 이 맞아도 확인하지 않는다(잠금 중 맞히기 시도를 막기 위해).
///
/// 시간은 `now` 클로저로 받으므로 검사에서 시계를 바꿔 끼울 수 있다.
final class PinThrottle {
    struct Config {
        var freeFailures = 5
        var baseLock: TimeInterval = 30
        var maxLock: TimeInterval = 15 * 60
        var globalWindow: TimeInterval = 60 * 60
        var globalMaxFailures = 30
        var maxTrackedClients = 512
        var forgetAfter: TimeInterval = 24 * 60 * 60
    }

    enum Decision: Equatable {
        case allowed
        /// 잠김. `retryAfter` 초 뒤에 다시 시도할 수 있다. `global` 이면 전체 상한에 걸린 것.
        case locked(retryAfter: Int, global: Bool)
    }

    private struct Entry {
        var failures = 0
        var lockedUntil: Date = .distantPast
        var lastSeen: Date
    }

    let config: Config
    private let now: () -> Date
    private let lock = NSLock()
    private var clients: [String: Entry] = [:]
    private var globalFailures: [Date] = []

    init(config: Config = Config(), now: @escaping () -> Date = Date.init) {
        self.config = config
        self.now = now
    }

    /// PIN 을 확인하기 전에 부른다. `.allowed` 일 때만 PIN 을 비교한다.
    func check(client: String) -> Decision {
        lock.lock(); defer { lock.unlock() }
        let t = now()
        pruneGlobal(t)
        if globalFailures.count >= config.globalMaxFailures, let oldest = globalFailures.first {
            return .locked(retryAfter: Self.seconds(oldest.addingTimeInterval(config.globalWindow).timeIntervalSince(t)), global: true)
        }
        if let e = clients[client], e.lockedUntil > t {
            return .locked(retryAfter: Self.seconds(e.lockedUntil.timeIntervalSince(t)), global: false)
        }
        return .allowed
    }

    /// 틀렸을 때. 이번 오답으로 잠겼으면 그 결정을 돌려준다.
    @discardableResult
    func recordFailure(client: String) -> Decision {
        lock.lock(); defer { lock.unlock() }
        let t = now()
        pruneGlobal(t)
        globalFailures.append(t)
        pruneClients(t)
        var e = clients[client] ?? Entry(lastSeen: t)
        e.failures += 1
        e.lastSeen = t
        if e.failures >= config.freeFailures {
            let level = e.failures - config.freeFailures            // 0, 1, 2, …
            let factor = pow(2.0, Double(min(level, 30)))
            let span = min(config.baseLock * factor, config.maxLock)
            e.lockedUntil = t.addingTimeInterval(span)
        }
        clients[client] = e
        if globalFailures.count >= config.globalMaxFailures, let oldest = globalFailures.first {
            return .locked(retryAfter: Self.seconds(oldest.addingTimeInterval(config.globalWindow).timeIntervalSince(t)), global: true)
        }
        if e.lockedUntil > t {
            return .locked(retryAfter: Self.seconds(e.lockedUntil.timeIntervalSince(t)), global: false)
        }
        return .allowed
    }

    /// 이 주소에 남은 무료 시도 횟수(잠금 전까지). 화면 안내용.
    func remainingTries(client: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        let used = clients[client]?.failures ?? 0
        return max(0, config.freeFailures - used)
    }

    /// 맞혔을 때. 그 주소의 기록만 지운다(전체 상한 기록은 시간이 지나야 빠진다).
    func recordSuccess(client: String) {
        lock.lock(); defer { lock.unlock() }
        clients[client] = nil
    }

    /// 새 PIN 을 만들면 그동안의 오답은 의미가 없으므로 모두 지운다.
    func reset() {
        lock.lock(); defer { lock.unlock() }
        clients.removeAll()
        globalFailures.removeAll()
    }

    private func pruneGlobal(_ t: Date) {
        let cutoff = t.addingTimeInterval(-config.globalWindow)
        if let i = globalFailures.firstIndex(where: { $0 > cutoff }) {
            if i > 0 { globalFailures.removeFirst(i) }
        } else {
            globalFailures.removeAll()
        }
    }

    /// 오래 조용한 주소는 잊고, 개수가 상한을 넘으면 잠기지 않은 것 중 오래된 것부터 지운다.
    private func pruneClients(_ t: Date) {
        clients = clients.filter { t.timeIntervalSince($0.value.lastSeen) < config.forgetAfter || $0.value.lockedUntil > t }
        guard clients.count >= config.maxTrackedClients else { return }
        let victims = clients
            .sorted { ($0.value.lockedUntil > t ? 1 : 0, $0.value.lastSeen) < ($1.value.lockedUntil > t ? 1 : 0, $1.value.lastSeen) }
            .prefix(clients.count - config.maxTrackedClients + 1)
        for v in victims { clients[v.key] = nil }
    }

    private static func seconds(_ interval: TimeInterval) -> Int { max(1, Int(interval.rounded(.up))) }
}
