// PIN 페어링·Origin 검사를 실제 서버 코드로 확인한다.
// 실행: node --test tests/web/pairing-server.test.js   (Node 18+, macOS 의 swiftc 필요)
//
// tests/swift/pair_server/main.swift 를 MacHelper 의 HTTPWebSocketConnection·Pairing 과 함께 컴파일해
// 127.0.0.1 의 빈 포트에 띄운다. 입력 주입·화면 미러·메뉴바는 묶지 않으므로 맥을 조작하지 않는다.
// 검사마다 서버를 새로 띄워 잠금 상태가 섞이지 않게 한다.
"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const net = require("node:net");
const crypto = require("node:crypto");
const { spawn, spawnSync } = require("node:child_process");

const ROOT = path.join(__dirname, "..", "..");
const SRC = path.join(ROOT, "MacHelper", "Sources");
const PIN = "246810";
const WRONG = "135791";

let binary = null;
let noSwift = null;     // swiftc 가 없으면 건너뛴다(macOS 가 아님 등)
let buildError = null;  // 컴파일이 실패하면 검사 실패
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "macpilot-pair-"));

test.before(() => {
  const swiftc = spawnSync("xcrun", ["--find", "swiftc"], { encoding: "utf8" });
  if (swiftc.status !== 0) { noSwift = "swiftc 없음(macOS·Xcode 명령줄 도구 필요)"; return; }
  const out = path.join(tmp, "pair_server");
  const files = ["HTTPWebSocketConnection", "Pairing", "PinThrottle", "PairForm", "OriginCheck", "InboundCommand"]
    .map((f) => path.join(SRC, f + ".swift"));
  files.push(path.join(ROOT, "tests", "swift", "pair_server", "main.swift"));
  const r = spawnSync("xcrun", ["swiftc", "-o", out, ...files], { encoding: "utf8" });
  if (r.status !== 0) { buildError = r.stderr; return; }
  binary = out;
});

test.after(() => { fs.rmSync(tmp, { recursive: true, force: true }); });

/** 서버를 띄우고 포트를 받는다 */
function startServer(t, env = {}) {
  if (noSwift) { t.skip(noSwift); return null; }
  if (!binary) throw new Error("검사 서버 컴파일 실패:\n" + buildError);
  const child = spawn(binary, [], { env: { ...process.env, MP_TEST_PIN: PIN, ...env }, stdio: ["ignore", "pipe", "pipe"] });
  t.after(() => child.kill());
  return new Promise((resolve, reject) => {
    let buf = "";
    const timer = setTimeout(() => reject(new Error("서버가 포트를 알리지 않음")), 10000);
    child.stdout.on("data", (d) => {
      buf += d;
      const m = buf.match(/PORT (\d+)/);
      if (m) { clearTimeout(timer); resolve(Number(m[1])); }
    });
    child.on("exit", (code) => { clearTimeout(timer); reject(new Error("서버 종료 " + code)); });
  });
}

/** 원본 HTTP 요청을 보내고 연결이 닫힐 때까지 받은 응답 전체를 돌려준다. parts 는 나눠 보낼 조각들. */
function rawRequest(port, parts, gapMs = 0) {
  return new Promise((resolve, reject) => {
    const sock = net.connect(port, "127.0.0.1");
    const chunks = [];
    sock.on("data", (d) => chunks.push(d));
    sock.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    sock.on("error", reject);
    sock.setTimeout(8000, () => { sock.destroy(); resolve(Buffer.concat(chunks).toString("utf8")); });
    let i = 0;
    const next = () => {
      if (i >= parts.length) return;
      sock.write(parts[i++]);
      if (i < parts.length) setTimeout(next, gapMs);
    };
    sock.on("connect", next);
  });
}

function parse(resp) {
  const [head, ...rest] = resp.split("\r\n\r\n");
  const lines = head.split("\r\n");
  const status = Number(lines[0].split(" ")[1]);
  const headers = {};
  for (const l of lines.slice(1)) {
    const i = l.indexOf(":");
    if (i > 0) headers[l.slice(0, i).trim().toLowerCase()] = l.slice(i + 1).trim();
  }
  return { status, headers, body: rest.join("\r\n\r\n") };
}

function get(port, p, extra = "") {
  return rawRequest(port, [`GET ${p} HTTP/1.1\r\nHost: 127.0.0.1:${port}\r\n${extra}\r\n`]).then(parse);
}

function postPin(port, pin, { split = false } = {}) {
  const body = "pin=" + encodeURIComponent(pin);
  const head = `POST /pair HTTP/1.1\r\nHost: 127.0.0.1:${port}\r\nContent-Type: application/x-www-form-urlencoded\r\nContent-Length: ${Buffer.byteLength(body)}\r\n\r\n`;
  return rawRequest(port, split ? [head, body] : [head + body], 150).then(parse);
}

/** WebSocket 핸드셰이크. 101 이면 ping 을 보내 pong 을 받아 본다. */
function wsTry(port, { origin, cookie, host } = {}) {
  return new Promise((resolve, reject) => {
    const sock = net.connect(port, "127.0.0.1");
    const key = crypto.randomBytes(16).toString("base64");
    let buf = Buffer.alloc(0);
    let upgraded = false;
    const done = (v) => { sock.destroy(); resolve(v); };
    sock.setTimeout(5000, () => done({ status: upgraded ? 101 : 0, pong: null }));
    sock.on("error", reject);
    sock.on("end", () => done({ status: upgraded ? 101 : (parse(buf.toString("utf8")).status || 0), pong: null }));
    sock.on("connect", () => {
      let req = `GET /ws HTTP/1.1\r\nHost: ${host || "127.0.0.1:" + port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: ${key}\r\nSec-WebSocket-Version: 13\r\n`;
      if (origin) req += `Origin: ${origin}\r\n`;
      if (cookie) req += `Cookie: ${cookie}\r\n`;
      sock.write(req + "\r\n");
    });
    sock.on("data", (d) => {
      buf = Buffer.concat([buf, d]);
      if (!upgraded) {
        const end = buf.indexOf("\r\n\r\n");
        if (end < 0) return;
        const head = parse(buf.slice(0, end + 4).toString("utf8"));
        if (head.status !== 101) return; // 닫힐 때 end 에서 처리
        const expect = crypto.createHash("sha1").update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
        assert.equal(head.headers["sec-websocket-accept"], expect);
        upgraded = true;
        buf = buf.slice(end + 4);
        sock.write(maskedText(JSON.stringify({ t: "ping", id: 7 })));
      }
      if (upgraded && buf.length >= 2) {
        const len = buf[1] & 0x7f;
        if (buf.length >= 2 + len) done({ status: 101, pong: JSON.parse(buf.slice(2, 2 + len).toString("utf8")) });
      }
    });
  });
}

function maskedText(str) {
  const payload = Buffer.from(str, "utf8");
  const mask = crypto.randomBytes(4);
  const out = Buffer.alloc(2 + 4 + payload.length);
  out[0] = 0x81;
  out[1] = 0x80 | payload.length;
  mask.copy(out, 2);
  for (let i = 0; i < payload.length; i++) out[6 + i] = payload[i] ^ mask[i % 4];
  return out;
}

function cookieFrom(res) {
  const sc = res.headers["set-cookie"];
  assert.ok(sc, "Set-Cookie 가 있어야 한다");
  return sc.split(";")[0];
}

test("쿠키가 없으면 PIN 입력 페이지를 받고, 양식은 POST 로 보낸다", async (t) => {
  const port = await startServer(t); if (!port) return;
  const res = await get(port, "/");
  assert.equal(res.status, 200);
  assert.match(res.body, /<form[^>]*action="\/pair"[^>]*method="post"/);
});

test("주소 쿼리의 PIN 은 읽지 않는다", async (t) => {
  const port = await startServer(t); if (!port) return;
  const res = await get(port, `/pair?pin=${PIN}`);
  assert.equal(res.status, 200);
  assert.equal(res.headers["set-cookie"], undefined, "GET 으로는 쿠키를 주지 않는다");
});

test("맞는 PIN 을 POST 하면 303 과 쿠키, 그 쿠키로 같은 Origin WebSocket 이 열리고 ping 에 pong", async (t) => {
  const port = await startServer(t); if (!port) return;
  const res = await postPin(port, PIN);
  assert.equal(res.status, 303);
  assert.equal(res.headers.location, "/");
  assert.match(res.headers["set-cookie"], /HttpOnly/);
  const cookie = cookieFrom(res);
  const page = await get(port, "/", `Cookie: ${cookie}\r\n`);
  assert.doesNotMatch(page.body, /action="\/pair"/, "쿠키가 있으면 PIN 페이지가 아니다(검사 서버엔 웹 파일이 없어 404)");
  const ws = await wsTry(port, { origin: `http://127.0.0.1:${port}`, cookie });
  assert.equal(ws.status, 101);
  assert.deepEqual(ws.pong, { t: "pong", id: 7 });
});

test("본문이 머리와 따로 와도 PIN 을 읽는다", async (t) => {
  const port = await startServer(t); if (!port) return;
  const res = await postPin(port, PIN, { split: true });
  assert.equal(res.status, 303);
});

test("Content-Length 가 너무 크면 413, 없으면 411", async (t) => {
  const port = await startServer(t); if (!port) return;
  const big = parse(await rawRequest(port, [`POST /pair HTTP/1.1\r\nHost: x\r\nContent-Length: 999999\r\n\r\n`]));
  assert.equal(big.status, 413);
  const none = parse(await rawRequest(port, [`POST /pair HTTP/1.1\r\nHost: x\r\n\r\npin=${PIN}`]));
  assert.equal(none.status, 411);
});

test("Origin 의 호스트가 Host 와 다르면 쿠키가 있어도 WebSocket 을 막는다", async (t) => {
  const port = await startServer(t); if (!port) return;
  const cookie = cookieFrom(await postPin(port, PIN));
  assert.equal((await wsTry(port, { origin: "https://evil.example", cookie })).status, 403);
  assert.equal((await wsTry(port, { origin: "null", cookie })).status, 403);
  assert.equal((await wsTry(port, { origin: `http://localhost:${port}`, cookie })).status, 403, "Host 가 127.0.0.1 이면 localhost Origin 도 다르다");
  const viaName = await wsTry(port, { origin: `http://my-mac.local:${port}`, host: `my-mac.local:${port}`, cookie });
  assert.equal(viaName.status, 101, "이름으로 열었으면 Host·Origin 이 같아 통과");
});

test("쿠키가 없거나 틀리면 WebSocket 을 끊는다", async (t) => {
  const port = await startServer(t); if (!port) return;
  assert.notEqual((await wsTry(port, { origin: `http://127.0.0.1:${port}` })).status, 101);
  assert.notEqual((await wsTry(port, { origin: `http://127.0.0.1:${port}`, cookie: "mp_auth=" + "0".repeat(64) })).status, 101);
});

test("5번 틀리면 잠기고, 잠긴 동안에는 맞는 PIN 도 받지 않으며, 시간이 지나면 풀린다", async (t) => {
  const port = await startServer(t, { MP_TEST_LOCK_SEC: "2" }); if (!port) return;
  for (let i = 1; i <= 4; i++) {
    const r = await postPin(port, WRONG);
    assert.equal(r.status, 403, `${i}번째 오답`);
    assert.equal(r.headers["set-cookie"], undefined);
  }
  const fifth = await postPin(port, WRONG);
  assert.equal(fifth.status, 429);
  assert.equal(fifth.headers["retry-after"], "2");
  const during = await postPin(port, PIN);
  assert.equal(during.status, 429, "잠긴 동안에는 맞는 PIN 도 429");
  assert.equal(during.headers["set-cookie"], undefined);
  await new Promise((r) => setTimeout(r, 2200));
  const after = await postPin(port, PIN);
  assert.equal(after.status, 303, "잠금이 풀리면 맞는 PIN 으로 들어간다");
});

test("동시에 보낸 오답들도 주소별 5번 안에서 막힌다", async (t) => {
  const port = await startServer(t, { MP_TEST_LOCK_SEC: "30" }); if (!port) return;
  const rs = await Promise.all(Array.from({ length: 40 }, () => postPin(port, WRONG)));
  const compared = rs.filter((r) => r.status === 403).length;
  const locked = rs.filter((r) => r.status === 429).length;
  assert.equal(compared + locked, 40, "모든 응답이 403 또는 429");
  assert.ok(compared <= 4, `PIN 을 비교한 오답은 4번까지(실제 ${compared})`);
  const ok = await postPin(port, PIN);
  assert.equal(ok.status, 429, "잠긴 동안에는 맞는 PIN 도 받지 않는다");
});
