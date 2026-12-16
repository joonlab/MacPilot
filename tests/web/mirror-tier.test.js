// 미러 자동 화질 단계 고르기 검사.
// 실행: node --test tests/web/mirror-tier.test.js
// app.js 의 "// <mirror-tier>" ~ "// </mirror-tier>" 구간(순수 함수)만 떼어 평가한다.
"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

function loadTier() {
  const src = fs.readFileSync(path.join(__dirname, "..", "..", "MacHelper", "Web", "app.js"), "utf8");
  const start = src.indexOf("// <mirror-tier>");
  const end = src.indexOf("// </mirror-tier>");
  assert.ok(start > 0 && end > start, "app.js 에 <mirror-tier> 표시 구간이 있어야 한다");
  const body = src.slice(start, end);
  // eslint-disable-next-line no-new-func
  return new Function(body + "\nreturn { MIRROR_TIERS, MIRROR_QUALITY, MIRROR_DEFAULT_TIER, RTT_WINDOW, pushRtt, rttMedian, pickTierIndex, mirrorConfigFor };")();
}
const T = loadTier();
const width = (i) => T.MIRROR_TIERS[i].w;

test("RTT 를 모르면 기본 단계(1100px)", () => {
  assert.equal(T.pickTierIndex(null, null), T.MIRROR_DEFAULT_TIER);
  assert.equal(width(T.pickTierIndex(null, null)), 1100);
  assert.equal(T.pickTierIndex(null, 3), 3, "측정이 끊겨도 지금 단계를 유지");
});

test("처음 측정값으로 맞는 단계를 바로 고른다", () => {
  assert.equal(width(T.pickTierIndex(5, null)), 1400);
  assert.equal(width(T.pickTierIndex(12, null)), 1400);
  assert.equal(width(T.pickTierIndex(25, null)), 1100);
  assert.equal(width(T.pickTierIndex(45, null)), 900);
  assert.equal(width(T.pickTierIndex(300, null)), 720);
});

test("지연이 늘면 바로 내린다", () => {
  assert.equal(T.pickTierIndex(40, 0), 2);
  assert.equal(T.pickTierIndex(500, 0), 3);
});

test("지연이 줄면 여유가 있을 때 한 단계씩만 올린다", () => {
  assert.equal(T.pickTierIndex(25, 2), 2, "30ms 한도의 75%(22.5ms) 를 넘으면 유지");
  assert.equal(T.pickTierIndex(20, 2), 1, "22.5ms 이하면 한 단계 올림");
  assert.equal(T.pickTierIndex(2, 3), 2, "한 번에 한 단계만");
  assert.equal(T.pickTierIndex(10, 1), 1, "12ms 의 75%(9ms) 를 넘으면 유지");
  assert.equal(T.pickTierIndex(8, 1), 0);
});

test("중앙값은 튀는 표본 하나에 흔들리지 않는다", () => {
  assert.equal(T.rttMedian([]), null);
  assert.equal(T.rttMedian([10, 200, 12, 11, 13]), 12);
  assert.equal(T.rttMedian([10, 20]), 15);
});

test("pushRtt 는 최근 RTT_WINDOW 개만 남기고 잘못된 값은 버린다", () => {
  let s = [];
  for (let i = 1; i <= 8; i++) s = T.pushRtt(s, i);
  assert.deepEqual(s, [4, 5, 6, 7, 8]);
  assert.equal(s.length, T.RTT_WINDOW);
  assert.deepEqual(T.pushRtt([1], NaN), [1]);
  assert.deepEqual(T.pushRtt([1], -3), [1]);
  assert.deepEqual(T.pushRtt([1], Infinity), [1]);
});

test("고정 화질 설정은 RTT 와 상관없이 그 값", () => {
  assert.equal(T.mirrorConfigFor("high", 3).w, 2560);
  assert.equal(T.mirrorConfigFor("max", 0).w, 3840);
  assert.equal(T.mirrorConfigFor("auto", 3).w, 720);
  assert.equal(T.mirrorConfigFor("auto", null).w, 1100);
  assert.equal(T.mirrorConfigFor("auto", 99).w, 720, "범위 밖 번호는 끝 단계로");
});

test("측정 흐름: 표본이 쌓이며 단계가 실제로 바뀐다", () => {
  // app.js onPong → onLatencyChanged 와 같은 순서로 흉내 낸다.
  let samples = [], tier = T.pickTierIndex(null, null);
  const seen = [width(tier)];
  const feed = (ms) => {
    samples = T.pushRtt(samples, ms);
    const next = T.pickTierIndex(T.rttMedian(samples), tier);
    if (next !== tier) { tier = next; seen.push(width(tier)); }
  };
  [5, 6, 5, 4, 6].forEach(feed);                 // 같은 Wi-Fi: 빠름
  assert.equal(width(tier), 1400);
  feed(80); feed(90);                           // 느린 표본 2개: 중앙값은 아직 빠름
  assert.equal(width(tier), 1400, "튀는 표본 몇 개로는 내리지 않는다");
  [85, 95, 100].forEach(feed);                  // 느린 표본이 과반: 바로 맨 아래로
  assert.equal(width(tier), 720);
  [20, 20, 20, 20, 20].forEach(feed);           // 회복: 한 단계씩
  assert.equal(width(tier), 1100);
  [20, 20, 20].forEach(feed);
  assert.equal(width(tier), 1100, "20ms 는 1400px 단계에 오를 만큼 빠르지 않다");
  assert.deepEqual(seen, [1100, 1400, 720, 900, 1100]);
});
