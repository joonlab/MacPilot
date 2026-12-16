// 검사 전용 서버: 실제 HTTPWebSocketConnection·Pairing 을 127.0.0.1 의 빈 포트에 띄운다.
// 입력 주입(EventInjector)·화면 미러·메뉴바는 묶지 않는다. 명령은 ping 에만 pong 으로 답한다.
// tests/web/pairing-server.test.js 가 컴파일해 띄운다. 시작하면 "PORT <번호>" 한 줄을 찍는다.
//
// 환경 변수: MP_TEST_PIN(필수, 6자리), MP_TEST_LOCK_SEC(주소별 첫 잠금 초, 기본 2)
import Foundation
import Network

guard let pin = ProcessInfo.processInfo.environment["MP_TEST_PIN"], pin.count == 6 else {
    FileHandle.standardError.write(Data("MP_TEST_PIN 이 필요합니다\n".utf8))
    exit(2)
}
var cfg = PinThrottle.Config()
cfg.baseLock = TimeInterval(ProcessInfo.processInfo.environment["MP_TEST_LOCK_SEC"].flatMap(Double.init) ?? 2)
let pairing = Pairing(pin: pin, enabled: true, throttle: PinThrottle(config: cfg))

let params = NWParameters.tcp
params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
let listener = try NWListener(using: params)
var live: [ObjectIdentifier: HTTPWebSocketConnection] = [:]
let q = DispatchQueue(label: "pair-test-server")

listener.stateUpdateHandler = { state in
    if case .ready = state, let port = listener.port {
        print("PORT \(port.rawValue)")
        fflush(stdout)
    }
    if case let .failed(err) = state {
        FileHandle.standardError.write(Data("listener failed: \(err)\n".utf8))
        exit(1)
    }
}
listener.newConnectionHandler = { conn in
    let client = HTTPWebSocketConnection(connection: conn, pairing: pairing)
    let key = ObjectIdentifier(client)
    client.onCommand = { [weak client] cmd in
        if let pong = InboundCommand.pongJSON(for: cmd) { client?.sendText(pong) }
    }
    client.onClose = { q.async { live[key] = nil } }
    q.async {
        live[key] = client
        client.start()
    }
}
listener.start(queue: q)
dispatchMain()
