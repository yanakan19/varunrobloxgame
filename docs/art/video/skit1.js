// Social skit 1, "Sent my move at 9am. It's 9pm.": 1080x1920, 30 fps, 15 s, no sound.
//   node docs/art/video/make.js <work> && node docs/art/video/skit1.js <work>
// The chat bubbles are drawn here and copy no real app. The game screens are the
// trailer's simulator renders, taken from <work>/shots.
const fs = require("fs"), path = require("path"), os = require("os"), cp = require("child_process");
const { chromium } = require("playwright");

const WORK = path.resolve(process.argv[2] || path.join(os.tmpdir(), "quick-play-games-video"));
const OUT = path.join(__dirname, "skit-1.mp4");
const FPS = 30, SECONDS = 15;

const data = (file, type) => `data:${type};base64,` + fs.readFileSync(file).toString("base64");
const shot = (name) => data(path.join(WORK, "shots", `t_${name}.png`), "image/png");
const font = data(path.join(__dirname, "../node_modules/@fontsource/lilita-one/files/lilita-one-latin-400-normal.woff2"), "font/woff2");

const page = () => `<style>
@font-face { font-family: L; src: url(${font}) }
* { margin: 0; box-sizing: border-box; font-family: L, sans-serif }
body { width: 1080px; height: 1920px; overflow: hidden; background: #e8e0ff; color: #241640; position: relative }
.title { position: absolute; top: 170px; left: 70px; right: 70px; text-align: center; font-size: 76px; line-height: 1.15 }
.scene { position: absolute; top: 480px; left: 0; right: 0; bottom: 0; display: none }
.chat { position: absolute; top: 440px; left: 60px; right: 60px; height: 1180px; background: #fff; border-radius: 60px; overflow: hidden; font-family: sans-serif }
.chat * { font-family: -apple-system, Inter, Roboto, Arial, sans-serif }
.head { position: relative; z-index: 2; height: 190px; background: #f6f6f8; border-bottom: 3px solid #d9d9de; text-align: center; padding-top: 22px; font-size: 34px; color: #111 }
.head b { display: block; width: 92px; height: 92px; margin: 0 auto 8px; border-radius: 50%; background: #a9a9b0; color: #fff; font-size: 48px; line-height: 92px; font-weight: 600 }
.back { z-index: 3; position: absolute; left: 36px; top: 60px; font-size: 80px; color: #0a7aff }
.log { position: absolute; left: 36px; right: 36px; bottom: 140px; display: flex; flex-direction: column; gap: 16px }
.msg { max-width: 660px; padding: 24px 36px; border-radius: 44px; font-size: 46px; line-height: 1.25; color: #000; background: #e9e9eb; align-self: flex-start }
.msg.me { background: #0a7aff; color: #fff; align-self: flex-end }
.stamp { align-self: center; font-size: 30px; color: #8a8a8e; margin: 14px 0 2px; font-weight: 600 }
.read { align-self: flex-end; font-size: 30px; color: #8a8a8e; font-weight: 600; margin-top: -6px }
.game { width: 440px; padding: 0; overflow: hidden }
.game .art { height: 210px; font-size: 120px; line-height: 210px; text-align: center; background: #1f9d6b }
.game span { display: block; padding: 18px 30px; font-size: 38px }
.dots { font-size: 56px; letter-spacing: 8px; color: #8a8a8e }
.input { position: absolute; left: 36px; right: 36px; bottom: 34px; height: 82px; border: 3px solid #d9d9de; border-radius: 42px; padding: 18px 32px; font-size: 34px; color: #a0a0a6 }
.small { position: absolute; left: 0; right: 0; text-align: center; font-size: 52px; color: #64558c }
.phones { display: flex; justify-content: center; gap: 36px }
.phones img { width: 456px; border-radius: 44px; border: 9px solid #241640; background: #fff }
.end { text-align: center; font-size: 92px; line-height: 1.2 }
.name { margin-top: 40px; font-size: 64px; color: #6638d2 }
</style>
<div class="title" id="title">When your talking stage takes all day to move</div>

<div class="chat" id="chat">
  <div class="head"><b>S</b>Sam</div><div class="back">‹</div>
  <div class="log">
    <div class="stamp" data-at="0.2">Today 9:00 AM</div>
    <div class="msg me game" data-at="0.3"><div class="art">🎱</div><span>Your turn</span></div>
    <div class="msg dots" data-at="1.2" data-to="2.2">•••</div>
    <div class="stamp" data-at="2.2">9:05 AM</div>
    <div class="msg game" data-at="2.2"><div class="art">🎱</div><span>Your turn</span></div>
    <div class="msg me game" data-at="3.4"><div class="art">🎱</div><span>Your turn</span></div>
    <div class="read" data-at="3.9" data-to="7.6">Delivered</div>
    <div class="msg dots" data-at="4.6" data-to="5.8">•••</div>
    <div class="stamp" data-at="6.0">Today 11:48 PM</div>
    <div class="stamp" data-at="6.8">Tomorrow 2:30 PM</div>
    <div class="read" data-at="7.6">Read 9:06 AM</div>
    <div class="msg me" data-at="8.3">ok new plan</div>
    <div class="msg me" data-at="9.0">join my code: ZH853</div>
    <div class="msg" data-at="9.8">omw</div>
  </div>
  <div class="input">Message</div>
</div>

<div class="scene" id="ready"><div class="phones"><img src="${shot("ready_a")}"><img src="${shot("ready_b")}"></div></div>
<div class="scene" id="play"><div class="phones"><img src="${shot("match_a")}"><img src="${shot("match_b")}"></div></div>

<div class="scene" id="end">
  <div class="end" style="margin-top:160px">Same kind of games.<br>No waiting.</div>
  <div class="end name">Quick Play Games<br>on Roblox</div>
</div>

<script>
const $ = (id) => document.getElementById(id);
const show = (id, on) => ($(id).style.display = on ? "block" : "none");
const pop = (id, t, at) => {
  const k = Math.min(1, Math.max(0, (t - at) / 0.2));
  $(id).style.opacity = k;
  $(id).style.transform = "translateY(" + (1 - k) * 30 + "px)";
};
window.draw = (t) => {
  const scene = t < 10.6 ? "chat" : t < 11.8 ? "ready" : t < 13 ? "play" : "end";
  $("chat").style.display = scene === "chat" ? "block" : "none";
  for (const id of ["ready", "play", "end"]) show(id, id === scene);
  for (const el of document.querySelectorAll("[data-at]")) {
    const at = +el.dataset.at, on = t >= at && t < +(el.dataset.to || 99);
    const k = Math.min(1, (t - at) / 0.2);
    el.style.display = on ? "block" : "none";
    el.style.opacity = k;
    el.style.transform = "translateY(" + (1 - k) * 24 + "px)";
  }
  $("title").style.display = t < 13 ? "block" : "none";
};
</script>`;

(async () => {
  const browser = await chromium.launch();
  const tab = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
  await tab.setContent(page());
  await tab.evaluate(() => document.fonts.ready);
  const ff = cp.spawn("ffmpeg", ["-y", "-loglevel", "error", "-f", "image2pipe", "-framerate", String(FPS), "-i", "-",
    "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-movflags", "+faststart", OUT], { stdio: ["pipe", "inherit", "inherit"] });
  for (let i = 0; i < SECONDS * FPS; i++) {
    await tab.evaluate((t) => window.draw(t), i / FPS);
    ff.stdin.write(await tab.screenshot({ type: "jpeg", quality: 92 }));
  }
  ff.stdin.end();
  await new Promise((ok, no) => ff.on("close", (c) => (c ? no(new Error("ffmpeg " + c)) : ok())));
  await browser.close();
  console.log(OUT);
})();
