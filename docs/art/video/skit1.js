// Social skit 1, "Sent my move at 9am. It's 9pm.": 1080x1920, 30 fps, 12 s, no sound.
//   node docs/art/video/make.js <work> && node docs/art/video/skit1.js <work>
// The chat bubbles are drawn here and copy no real app. The game screens are the
// trailer's simulator renders, taken from <work>/shots.
const fs = require("fs"), path = require("path"), os = require("os"), cp = require("child_process");
const { chromium } = require("playwright");

const WORK = path.resolve(process.argv[2] || path.join(os.tmpdir(), "quick-play-games-video"));
const OUT = path.join(__dirname, "skit-1.mp4");
const FPS = 30, SECONDS = 12;

const data = (file, type) => `data:${type};base64,` + fs.readFileSync(file).toString("base64");
const shot = (name) => data(path.join(WORK, "shots", `t_${name}.png`), "image/png");
const font = data(path.join(__dirname, "../node_modules/@fontsource/lilita-one/files/lilita-one-latin-400-normal.woff2"), "font/woff2");

const page = () => `<style>
@font-face { font-family: L; src: url(${font}) }
* { margin: 0; box-sizing: border-box; font-family: L, sans-serif }
body { width: 1080px; height: 1920px; overflow: hidden; background: #e8e0ff; color: #241640; position: relative }
.title { position: absolute; top: 170px; left: 70px; right: 70px; text-align: center; font-size: 76px; line-height: 1.15 }
.scene { position: absolute; top: 480px; left: 0; right: 0; bottom: 0; display: none }
.clock { text-align: center; font-size: 150px }
.bubble { position: absolute; max-width: 720px; padding: 34px 48px; border-radius: 48px; font-size: 60px; border: 7px solid #241640 }
.me { right: 110px; background: #1f5fc9; color: #fff }
.them { left: 90px; background: #fff }
.small { position: absolute; left: 0; right: 0; text-align: center; font-size: 52px; color: #64558c }
.phones { display: flex; justify-content: center; gap: 36px }
.phones img { width: 456px; border-radius: 44px; border: 9px solid #241640; background: #fff }
.end { text-align: center; font-size: 92px; line-height: 1.2 }
.name { margin-top: 40px; font-size: 64px; color: #6638d2 }
</style>
<div class="title" id="title">When your talking stage takes all day to move</div>

<div class="scene" id="wait">
  <div class="clock" id="clock">9:00 AM</div>
  <div class="bubble me" id="sent" style="top:300px">your turn 👀</div>
  <div class="small" id="seen" style="top:470px">Delivered</div>
  <div class="bubble them" id="typing" style="top:600px">• • •</div>
</div>

<div class="scene" id="invite">
  <div class="bubble me" style="top:80px">ok new plan</div>
  <div class="bubble me" id="code" style="top:260px">join my code: ZH853</div>
  <div class="bubble them" id="yes" style="top:470px">omw</div>
</div>

<div class="scene" id="ready"><div class="phones"><img src="${shot("ready_a")}"><img src="${shot("ready_b")}"></div></div>
<div class="scene" id="play"><div class="phones"><img src="${shot("match_a")}"><img src="${shot("match_b")}"></div></div>

<div class="scene" id="end">
  <div class="end" style="margin-top:160px">Same kind of games.<br>No waiting.</div>
  <div class="end name">Quick Play Games<br>on Roblox · 16+</div>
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
  const scene = t < 5 ? "wait" : t < 7.2 ? "invite" : t < 8.6 ? "ready" : t < 10 ? "play" : "end";
  for (const id of ["wait", "invite", "ready", "play", "end"]) show(id, id === scene);
  // 9 in the morning to 9 at night, between 1.6 s and 3.8 s
  const minutes = 540 + Math.round(Math.min(1, Math.max(0, (t - 1.6) / 2.2)) * 48) * 15;
  const h = Math.floor(minutes / 60);
  $("clock").textContent = ((h + 11) % 12 + 1) + ":" + String(minutes % 60).padStart(2, "0") + (h < 12 ? " AM" : " PM");
  pop("sent", t, 0.4);
  pop("seen", t, 1.0);
  pop("typing", t, 3.9);
  if (t > 4.6) $("typing").style.opacity = 0; // they stop typing
  pop("code", t, 5.7);
  pop("yes", t, 6.4);
  $("title").style.display = t < 10 ? "block" : "none";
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
