// The Quick Play Games trailer: 1920x1080, 30 fps, 28 s, no sound.
//   node docs/art/video/make.js [work folder]   (delete <work>/shots to capture again)
// Screens come from the project's simulator, run on a copy of the repo in the work folder
// so that nothing else in the repo is touched. Needs luau, ffmpeg, playwright and docs/art/node_modules.
const fs = require("fs"), path = require("path"), os = require("os");
const cp = require("child_process");
const REPO = path.resolve(__dirname, "../../..");
const WORK = path.resolve(process.argv[2] || path.join(os.tmpdir(), "quick-play-games-video"));
const SHOTS = path.join(WORK, "shots"), KEYS = path.join(WORK, "keys");
const OUT = path.join(__dirname, "trailer.mp4");
const { chromium } = require("playwright"); // installed globally (NODE_PATH)
const FPS = 30;

const SPEC = String.raw`--!nocheck
return function(t)
	local PHONE = Vector2.new(390, 844)
	local PC = Vector2.new(1440, 810)
	-- Only sheets that are uploaded in Ui/Images are drawn as pictures.
	local OFF = { "games-3", "play-darts", "play-goal", "play-map", "play-sea", "shapes-1", "shapes-2" }

	local function theme(world, c)
		c:run(function()
			local found = game:GetService("Players").LocalPlayer.PlayerScripts:FindFirstChild("Theme", true)
			require(found).set("light")
		end)
		world:advance(0.3)
	end
	local function boot(size, two)
		local world = t.World.new({ pictures = true })
		world:setFriends(1, 2)
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = size })
		local b = two and server:join({ UserId = 2, Name = "Sam", viewport = size })
		world:advance(3)
		for _, c in { a, b or nil } do
			local Images = c:require(c.ctx.playerScripts.Client.Ui.Images)
			for _, s in OFF do
				Images.sheets[s] = ""
			end
			theme(world, c)
		end
		return world, a, b
	end
	local function clear(world, c)
		if c:find({ Name = "HowTo" }) then
			c:key(Enum.KeyCode.Escape)
			world:advance(1)
		end
	end
	local function tap(world, c, name, settle)
		clear(world, c)
		local f = c:find({ Name = name, ClassName = "TextButton" }) or c:find({ Text = name, ClassName = "TextButton" })
		t.ok(f, "no button " .. name .. "\n" .. c:tree())
		c:reveal(f)
		c:tap(f)
		world:advance(settle or 0.7)
	end
	local function open(id, button)
		local world, a = boot(PHONE)
		tap(world, a, "SeeAll", 1)
		tap(world, a, id, 1)
		tap(world, a, button, 1.5)
		clear(world, a)
		world:advance(4)
		return world, a
	end

	t.test("home", function()
		for _, c in { { "phone", PHONE }, { "pc", PC } } do
			local world, a = boot(c[2])
			a:shot("t_home_" .. c[1])
		end
	end)
	t.test("four", function()
		local world, a = open("FourInARow", "Medium")
		for _, col in { 4, 3, 5, 2, 4 } do
			pcall(tap, world, a, "Column" .. col, 4)
		end
		a:shot("t_four")
	end)
	t.test("ttt", function()
		local world, a = open("TicTacToe", "Medium")
		for _, cell in { 5, 1, 3, 7, 9, 2 } do
			if not a:findText("won") then
				pcall(tap, world, a, "Cell" .. cell, 3)
			end
			if cell == 3 then
				a:shot("t_ttt")
			end
		end
	end)
	t.test("chess", function()
		local world, a = open("Chess", "Medium")
		local board = a:find({ Name = "Chess" }):FindFirstChild("Board", true)
		local function at(sq)
			local f, r = string.byte(sq, 1) - 97, tonumber(string.sub(sq, 2))
			local p, s = board.AbsolutePosition, board.AbsoluteSize
			return p + Vector2.new((f + 0.5) * s.X / 8, (8 - r + 0.5) * s.Y / 8)
		end
		for _, m in { { "e2", "e4" }, { "g1", "f3" }, { "f1", "c4" }, { "b1", "c3" }, { "d2", "d3" } } do
			a:drag({ at(m[1]), at(m[2]) }, 0.2)
			world:advance(5)
		end
		a:shot("t_chess")
	end)
	t.test("dots", function()
		local world, a = open("DotsAndBoxes", "Medium")
		local root = a:find({ Name = "DotsAndBoxes" })
		local step = (1 - 0.12) / 5
		for _, line in { 1, 31, 32, 6, 13, 40, 8, 45, 19, 52, 24, 3, 37, 27, 15, 56, 10, 33 } do
			local x, y
			if line <= 30 then
				x, y = 0.06 + ((line - 1) % 5 + 0.5) * step, 0.06 + ((line - 1) // 5) * step
			else
				x, y = 0.06 + ((line - 31) % 6) * step, 0.06 + ((line - 31) // 6 + 0.5) * step
			end
			local p = root.AbsolutePosition + Vector2.new(x * root.AbsoluteSize.X, y * root.AbsoluteSize.Y)
			a:drag({ p, p }, 0.05)
			world:advance(3)
		end
		a:shot("t_dots")
	end)
	t.test("wordguess", function()
		local world, a = open("WordGuess", "Practice")
		for _, word in { "CRANE", "MOIST", "PLUMB" } do
			for ch in string.gmatch(word, ".") do
				pcall(tap, world, a, "Key" .. ch, 0.1)
			end
			pcall(tap, world, a, "KeyEnter", 3)
		end
		a:shot("t_wordguess")
	end)
	for _, id in { "WordHunt", "Flags", "MathBattle" } do
		t.test(id, function()
			local world, a = open(id, "Practice")
			a:shot("t_" .. id)
		end)
	end

	for _, id in { "CupPong", "Pool", "MiniGolf", "SeaBattle" } do
		t.test(id, function()
			local world, a = open(id, if id == "MiniGolf" then "Practice" else "Medium")
			a:shot("t_" .. id)
		end)
	end

	t.test("lobby", function()
		local world, a, b = boot(PHONE, true)
		tap(world, a, "CreateLobby", 2)
		a:shot("t_lobby_alone")
		local code = a:find({ Name = "RoomCode" }).Text
		tap(world, b, "JoinCode", 1)
		b:type(b:find({ Name = "CodeInput" }), string.sub(code, 1, 3))
		world:advance(0.5)
		b:shot("t_join")
		tap(world, b, "Back", 1)
		tap(world, b, "JoinCode", 1)
		b:type(b:find({ Name = "CodeInput" }), code, true)
		world:advance(1)
		if not b:find({ Name = "Lobby" }) then
			tap(world, b, "Join", 1)
		end
		world:advance(5)
		a:run(function()
			game:GetService("ReplicatedStorage").Remotes.Call:InvokeServer("LobbySet", {
				picks = { "TicTacToe", "FourInARow", "Chess", "Pool", "CupPong", "WordHunt" },
				order = "picked",
				length = "short",
			})
		end)
		world:advance(1)
		a:shot("t_lobby_together")
		b:shot("t_lobby_friend")
		tap(world, a, "LobbyReady", 1)
		a:shot("t_ready_a")
		b:shot("t_ready_b")
		tap(world, b, "LobbyReady", 6)
		clear(world, a)
		clear(world, b)
		world:advance(3)
		a:shot("t_match_a")
		pcall(tap, world, a, "Cell5", 1.5)
		pcall(tap, world, b, "Cell1", 1.5)
		pcall(tap, world, a, "Cell3", 1.5)
		b:shot("t_match_b")
		a:shot("t_match_a")
	end)
end
`;

function capture() {
  const copy = path.join(WORK, "repo");
  fs.rmSync(copy, { recursive: true, force: true });
  for (const d of ["src", "tests", "tools", "docs/art/icons"]) {
    fs.cpSync(path.join(REPO, d), path.join(copy, d), {
      recursive: true,
      filter: (f) => !f.includes(`${path.sep}.out`) && !f.endsWith(".spec.luau"),
    });
  }
  fs.symlinkSync(path.join(REPO, "docs/art/node_modules"), path.join(copy, "docs/art/node_modules"));
  // Twice the pixels, and no grey stand-ins: no Roblox buttons, no placeholder avatars.
  const render = path.join(copy, "tests/harness/render.js");
  const edit = (from, to) => {
    const text = fs.readFileSync(render, "utf8");
    if (!text.includes(from)) throw new Error("render.js has changed: " + from);
    fs.writeFileSync(render, text.replace(from, to));
  };
  edit("deviceScaleFactor: 1", "deviceScaleFactor: 2");
  edit(" + btn(12, 44) + btn(64, 44)", "");
  edit('return `<svg style="position:absolute;left:0;top:0;opacity:${i.a}"',
    'return `<div style="position:absolute;inset:-2px;background:#fff"></div>`; `<svg');
  fs.writeFileSync(path.join(copy, "tests/sim/Trailer.spec.luau"), SPEC);
  cp.execFileSync(path.join(copy, "tools/shot.sh"), { stdio: ["ignore", "ignore", "inherit"] });
  fs.mkdirSync(SHOTS, { recursive: true });
  const from = path.join(copy, "tests/.out/shots");
  for (const f of fs.readdirSync(from)) {
    if (f.endsWith(".png")) fs.copyFileSync(path.join(from, f), path.join(SHOTS, f));
  }
}

const data = (file, type) => `data:${type};base64,` + fs.readFileSync(file).toString("base64");
const shot = (name) => data(path.join(SHOTS, `t_${name}.png`), "image/png");

// A phone screen, with the empty strip under Roblox's top bar cut off.
const phone = (name, label) =>
  `<figure class="card"><div class="phone"><img src="${shot(name)}"></div>${label ? `<figcaption>${label}</figcaption>` : ""}</figure>`;

// [seconds, caption, smaller line, screens]
const scenes = () => [
  [3.0, "Quick Play Games", "1v1 minigames on phone and PC",
    `<figure class="card"><div class="pc"><img src="${shot("home_pc")}"></div></figure>` + phone("home_phone")],
  [3.6, "Board games", "Against a friend or the CPU", ["chess", "four", "dots", "ttt"].map((n) => phone(n)).join("")],
  [3.6, "Aim, flick and putt", "", ["CupPong", "Pool", "MiniGolf", "SeaBattle"].map((n) => phone(n)).join("")],
  [3.6, "Words, flags and maths", "Practise on your own", ["wordguess", "WordHunt", "Flags", "MathBattle"].map((n) => phone(n)).join("")],
  [3.0, "1. Create a Lobby", "", phone("home_phone") + phone("lobby_alone")],
  [3.2, "2. Share the code or invite", "", phone("lobby_alone", "Robin") + phone("join", "Sam")],
  [2.8, "3. Both press Ready", "", phone("ready_a", "Robin") + phone("ready_b", "Sam")],
  [3.0, "Play one game or a mix", "", phone("match_a", "Robin") + phone("match_b", "Sam")],
  [2.2, "Quick Play Games", "Two players, or you against the CPU",
    ["chess", "CupPong", "wordguess", "Pool"].map((n) => phone(n)).join("")],
];

function page() {
  const fonts = path.join(REPO, "tests/harness/fonts");
  const face = (family, start) => {
    const file = fs.readdirSync(fonts).find((f) => f.startsWith(start) && f.endsWith(".woff2"));
    if (!file) throw new Error("no font " + start);
    return `@font-face{font-family:${family};src:url(${data(path.join(fonts, file), "font/woff2")})}`;
  };
  return `<!doctype html><meta charset="utf-8"><style>
${face("title", "fredoka-one")}${face("text", "nunito-latin-400")}
html,body{margin:0;width:1920px;height:1080px;overflow:hidden;background:#e4dcfb}
section{position:absolute;inset:0;opacity:0;background:#e4dcfb;color:#231545;text-align:center}
h1{font:400 92px/1 title;margin:0;position:absolute;left:0;right:0;top:34px}
p{font:400 46px/1 title;color:#5b34c9;margin:0;position:absolute;left:0;right:0;top:142px}
.row{position:absolute;left:0;right:0;top:212px;height:844px;display:flex;justify-content:center;align-items:flex-start;gap:40px}
figure{margin:0}
.phone,.pc{overflow:hidden;background:#f0ebfe;border:8px solid #231545;border-radius:36px;box-shadow:0 14px 30px rgba(35,21,69,.22)}
.phone{width:400px;height:826px}
.phone img{width:100%;height:100%;object-fit:cover;object-position:bottom;display:block}
figcaption{font:400 40px/1 title;margin-top:12px}
.labelled .phone{height:774px;width:374px}
.pc{width:1300px;height:731px;margin-top:48px}
.pc img{width:100%;display:block}
</style>` + scenes().map(([, title, sub, screens]) =>
    `<section><h1>${title}</h1><p>${sub}</p><div class="row${screens.includes("figcaption") ? " labelled" : ""}">${screens}</div></section>`).join("");
}

(async () => {
  if (!fs.existsSync(SHOTS)) capture();
  fs.mkdirSync(KEYS, { recursive: true });
  const list = scenes(), total = list.reduce((s, x) => s + x[0], 0);
  const browser = await chromium.launch();
  const p = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
  await p.setContent(page());
  await p.evaluate(() => Promise.all([document.fonts.ready, ...[...document.images].map((i) => i.decode())]));
  const ff = cp.spawn("ffmpeg", ["-y", "-loglevel", "error", "-f", "image2pipe", "-framerate", String(FPS), "-i", "-",
    "-an", "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", OUT],
    { stdio: ["pipe", "inherit", "inherit"] });
  const done = new Promise((ok, no) => ff.on("close", (c) => (c ? no(new Error("ffmpeg " + c)) : ok())));
  const frames = Math.round(total * FPS);
  for (let f = 0; f < frames; f++) {
    await p.evaluate(({ t, lengths }) => {
      const FADE = 0.4;
      let start = 0;
      document.querySelectorAll("section").forEach((s, i) => {
        const at = t - start, len = lengths[i];
        start += len;
        // each scene fades in over the one before it, which stays until it is covered
        const on = at >= 0 && at < len + FADE;
        s.style.opacity = !on ? 0 : i === 0 ? 1 : Math.min(1, at / FADE);
        if (!on) return;
        const ease = (x) => 1 - Math.pow(1 - Math.max(0, Math.min(1, x)), 3);
        s.querySelectorAll("figure").forEach((c, n) => {
          c.style.transform = `translateY(${(1 - ease((at - n * 0.08) / 0.7)) * 40}px)`;
        });
        s.querySelector(".row").style.transform = `scale(${1 + 0.012 * Math.min(1, at / len)})`;
      });
    }, { t: f / FPS, lengths: list.map((x) => x[0]) });
    const jpg = await p.screenshot({ type: "jpeg", quality: 95 });
    if (!ff.stdin.write(jpg)) await new Promise((ok) => ff.stdin.once("drain", ok));
  }
  ff.stdin.end();
  await done;
  await browser.close();
  // A still from each of the first eight scenes, then a sheet of them.
  let start = 0;
  list.slice(0, 8).forEach(([len], i) => {
    cp.execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-ss", (start + len * 0.75).toFixed(2), "-i", OUT,
      "-frames:v", "1", path.join(KEYS, `key${i + 1}.png`)]);
    start += len;
  });
  cp.execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-i", path.join(KEYS, "key%d.png"),
    "-vf", "scale=640:360,tile=2x4:padding=8:color=black", "-frames:v", "1", path.join(WORK, "contact-sheet.png")]);
  console.log(OUT, total + " s", (fs.statSync(OUT).size / 1e6).toFixed(1) + " MB");
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
