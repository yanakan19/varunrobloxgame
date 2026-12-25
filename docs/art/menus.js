// Menu screens. node menus.js [name ...]
const { tile, render } = require('./kit.js');
const { flair, names, how } = require('./flairs.js');

const G = { chess: ['Chess', 'The classic'], cup: ['Cup Pong', 'Sink every cup'], pool: ['8 Ball Pool', 'Clear your group'], four: ['Four in a Row', 'Drop and connect'], stack: ['Stack Up', 'Build it tall'], golf: ['Mini Golf', 'Fewest shots wins'], hunt: ['Word Hunt', 'Swipe words'], ttt: ['Tic-Tac-Toe', 'Three in a line'], sea: ['Sea Battle', 'Find the ships'], math: ['Math Battle', 'Fastest sums'], five: ['Five in a Row', 'Line up five'], race: ['21 Race', 'Get close to 21'], dots: ['Dots & Boxes', 'Claim squares'], flags: ['Flags', 'Name the flag'], filler: ['Filler', 'Flood the board'], guess: ['Word Guess', 'Crack the word'], anag: ['Anagrams', 'Unscramble'] };
const POP = ['pool', 'cup', 'four', 'chess', 'hunt', 'golf', 'ttt', 'sea', 'race', 'math', 'filler', 'stack', 'five', 'guess', 'dots', 'anag', 'flags'];
const FAV = ['chess', 'golf', 'cup', 'hunt', 'four', 'pool', 'race'];
const BOARD = ['four', 'chess', 'ttt', 'sea', 'five', 'dots', 'filler'];

// ---------- small parts ----------
const svg = (d, s = 24, f = 'currentColor', extra = '') => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="${f}" ${extra}>${d}</svg>`;
const ic = {
  play: '<path d="M7 4 L20 12 L7 20 Z" stroke="currentColor" stroke-width="3" stroke-linejoin="round"/>',
  social: '<circle cx="8" cy="8" r="4"/><circle cx="17" cy="9" r="3"/><path d="M1 21 q0-8 7-8 t7 8 z M16 21 q0-5-2-7 q9-3 9 7 z"/>',
  profile: '<circle cx="12" cy="7" r="5"/><path d="M3 22 q0-9 9-9 t9 9 z"/>',
  settings: '<path d="M10 2h4l.6 3 1.9.8 2.6-1.700 2.800 2.800-1.700 2.600.8 1.900 3 .6v4l-3 .6-.8 1.900 1.700 2.600-2.800 2.800-2.600-1.700-1.900.8-.6 3h-4l-.6-3-1.900-.8-2.600 1.700-2.800-2.800 1.700-2.600-.8-1.900-3-.6v-4l3-.6.8-1.900-1.700-2.600 2.800-2.800 2.600 1.700 1.900-.8z M12 8.5a3.5 3.5 0 1 0 0 7a3.5 3.5 0 1 0 0-7z" fill-rule="evenodd"/>',
};
const line = d => `<path d="${d}" fill="none" stroke="currentColor" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>`;
const back = line('M15 4 L7 12 L15 20'), next = line('M9 4 L17 12 L9 20'), shut = line('M5 5 L19 19 M19 5 L5 19'), tick = line('M4 12 L10 18 L20 6'), search = line('M10 3 a7 7 0 1 0 .1 0 M15 15 L21 21');
const star = (c, on, s = 24) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24"><path d="M12 2.500 L15 8.800 L21.800 9.600 L16.800 14.300 L18.100 21 L12 17.600 L5.900 21 L7.200 14.300 L2.200 9.600 L9 8.800 Z" fill="${on ? c.accent : c.line}" stroke="#241640" stroke-width="2" stroke-linejoin="round"/></svg>`;
const robux = (s = 16) => svg('<path d="M12 1 L21.500 6.500 V17.500 L12 23 L2.500 17.500 V6.500 Z M9 9 V15 H15 V9 Z" fill-rule="evenodd"/>', s);
const q = (t, cls = 't14', extra = '') => `<div class="${cls} quiet" style="${extra}">${t}</div>`;
const col = (gap, body, extra = '') => `<div class="col" style="gap:${gap}px;${extra}">${body}</div>`;
const row = (gap, body, extra = '') => `<div class="row" style="gap:${gap}px;${extra}">${body}</div>`;
const sp = '<div style="flex:1"></div>';
const card = (body, extra = '', cls = '') => `<div class="card ${cls}" style="${extra}">${body}</div>`;
const btn = (t, cls = '', extra = '') => `<div class="btn ${cls}" style="${extra}">${t}</div>`;
const ibtn = (c, d, extra = '') => `<div class="row" style="justify-content:center;width:44px;height:44px;flex:none;border:3px solid ${c.edge};border-radius:16px;background:${c.card};${extra}">${svg(d, 20)}</div>`;
const seg = (c, opts, sel, stretch = true) => row(8, opts.map((t, i) => `<div class="row" style="justify-content:center;height:44px;padding:0 ${stretch ? 4 : 16}px;${stretch ? 'flex:1 1 auto;' : ''}border:3px solid ${c.edge};border-radius:16px;font:16px FO;white-space:nowrap;background:${i === sel ? c.accent : c.card};color:${i === sel ? c.onAccent : c.text}">${t}</div>`).join(''));
const flairs = (l, s = 24) => row(4, l.map(f => flair(f, s)).join(''));
const tag = (n, l, cls = 't16') => row(8, `<span class="${cls}" style="font-family:FO;white-space:nowrap">${n}</span>${flairs(l)}`);
const av = (c, col_, n, s = 44) => `<div class="row" style="justify-content:center;width:${s}px;height:${s}px;flex:none;border-radius:50%;background:${c[col_]};border:3px solid ${c.edge};font:${s > 50 ? 28 : 20}px FO;color:${col_ === 'accent' ? c.onAccent : (c.bg === '#1A1130' ? c.onAccent : '#FFFFFF')}">${n[0]}</div>`;
const bar = (c, p, h = 16) => `<div style="height:${h}px;border-radius:${h}px;background:${c.well};border:3px solid ${c.edge};overflow:hidden"><div style="width:${p}%;height:100%;background:${c.accent}"></div></div>`;
const sw = (c, on) => `<div style="width:52px;height:32px;flex:none;border-radius:32px;border:3px solid ${c.edge};background:${on ? c.good : c.well};position:relative"><div style="position:absolute;top:1px;left:${on ? 21 : 1}px;width:24px;height:24px;border-radius:50%;background:#FFFFFF;border:3px solid ${c.edge}"></div></div>`;
const at = (x, y, w, body, extra = '') => `<div style="position:absolute;left:${x}px;top:${y}px;width:${w}px;${extra}">${body}</div>`;
const dots = (w) => `<div style="position:absolute;left:16px;top:8px;display:flex;gap:8px;z-index:9">${'<div style="width:44px;height:44px;border-radius:50%;background:#8884;border:1px solid #8886"></div>'.repeat(2)}</div>`;

// ---------- page frames ----------
const TABS = [['play', 'Play'], ['social', 'Social'], ['profile', 'Profile'], ['settings', 'Settings']];
function tabbed(c, wide, sel, body, W = 960) {
  if (wide) return dots() + at(0, 66, 1920, row(16, TABS.map(([i, t], n) => `<div class="btn ${n === sel ? 'main' : ''}" style="width:160px">${svg(ic[i], 20)}${t}</div>`).join(''), 'justify-content:center')) + at((1920 - W) / 2, 150, W, body);
  return dots() + `<div style="position:absolute;left:0;top:58px;width:390px;height:711px;overflow:hidden">${at(16, 8, 358, body)}</div>` +
    at(0, 769, 390, row(0, TABS.map(([i, t], n) => `<div class="col" style="flex:1;align-items:center;gap:4px;color:${n === sel ? c.text : c.quiet}"><div class="row" style="justify-content:center;width:56px;height:32px;border-radius:32px;${n === sel ? `background:${c.accent};color:${c.onAccent}` : ''}">${svg(ic[i], 20)}</div><span class="t12">${t}</span></div>`).join('')), `height:75px;padding-top:12px;background:${c.card};border-top:3px solid ${c.edge}`);
}
// sub screen: back button and title
function sub(c, wide, title, body, W = 960, right = '') {
  const head = row(12, ibtn(c, back) + `<div class="t28" style="white-space:nowrap">${title}</div>` + sp + right, 'height:44px;margin-bottom:16px');
  return dots() + (wide ? at((1920 - W) / 2, 66, W, head + body) : at(16, 66, 358, head + body));
}
const popup = (c, wide, under, body, W = 480) => under + `<div style="position:absolute;inset:0;background:${c.edge};opacity:.75"></div>` + `<div class="row" style="position:absolute;left:0;right:0;top:58px;bottom:0;justify-content:center">${card(body, `width:${wide ? W : 358}px`)}</div>` + dots();

// ---------- 1 home ----------
const gcard = (c, g, w, icon, fav, withSub) => card(`<div style="position:absolute;right:8px;top:8px">${star(c, fav)}</div>` + col(0, tile(g, icon) + `<div class="t16" style="font-family:FO;margin-top:12px;white-space:nowrap">${G[g][0]}</div>` + (withSub ? q(G[g][1], 't14', 'margin-top:4px;white-space:nowrap') : ''), 'align-items:center'), `position:relative;width:${w}px;flex:none;padding:16px ${w < 160 ? 12 : 16}px`);
const home = (c, wide) => {
  const who = col(4, tag('Hi, Alex', ['silver', 'g:golf', 'streak'], 't28') + q('Level 12 · 140 of 325 XP'));
  const rows = [['Favourites', FAV], ['Popular', POP], ['Board', BOARD]];
  const head = (n) => row(16, `<div class="t20">${n}</div>${sp}<div class="row t14" style="height:44px;gap:4px;color:${c.text}">See All${svg(next, 12)}</div>`);
  const strip = (l) => row(16, (wide ? l.slice(0, 7) : l.slice(0, 3)).map(g => gcard(c, g, wide ? (1600 - 96) / 7 : 148, wide ? 112 : 80, FAV.includes(g), true)).join(''), 'align-items:stretch;padding-bottom:5px');
  const sections = col(24, rows.slice(0, wide ? 3 : 2).map(([n, l]) => col(0, head(n) + strip(l))).join(''));
  if (!wide) return tabbed(c, wide, 0, who + col(16, btn('Quick Match', 'main') + row(12, btn('Join with Code', '', 'flex:1;padding:0 8px') + btn('Invite Friends', 'brand', 'flex:1;padding:0 8px')), 'margin:16px 0 24px') + sections);
  const arrows = [0, 1, 2].map(i => { const y = 352 + i * 281; return at(104, y, 44, ibtn(c, back)) + at(1772, y, 44, ibtn(c, next)); }).join('');
  return tabbed(c, wide, 0, row(16, who + sp + btn('Quick Match', 'main', 'width:240px') + btn('Join with Code') + btn('Invite Friends', 'brand'), 'height:52px;margin-bottom:24px') + sections, 1600) + arrows;
};
// ---------- 2 all games ----------
const all = (c, wide) => {
  const field = `<div class="row quiet" style="gap:8px;height:44px;padding:0 12px;border:3px solid ${c.edge};border-radius:16px;background:${c.well};${wide ? 'width:320px' : ''}">${svg(search, 16)}<span class="t16">Search games</span></div>`;
  const sort = seg(c, ['Popular', 'A to Z', 'Newest', 'Favourites'], 0, !wide), cat = seg(c, ['All', 'Board', 'Brain', 'Arcade'], 0, !wide);
  const tools = wide ? row(16, field + sp + sort + `<div style="width:3px;height:32px;background:${c.line}"></div>` + cat) : col(12, field + sort + cat);
  const w = wide ? (1600 - 96) / 7 : 171;
  const grid = `<div style="display:flex;flex-wrap:wrap;gap:${wide ? 24 : 16}px 16px;margin-top:24px">${POP.map(g => gcard(c, g, w, wide ? 112 : 88, FAV.includes(g), true)).join('')}</div>`;
  return sub(c, wide, 'All Games', tools + (wide ? grid : `<div style="height:${844 - 58 - 8 - 60 - 156}px;overflow:hidden">${grid}</div>`), 1600);
};
// ---------- 3 game page ----------
const game = (c, wide) => popup(c, wide, home(c, wide),
  row(8, ibtn(c, '').replace(/<svg.*<\/svg>/, star(c, true)) + sp + ibtn(c, shut)) +
  col(0, tile('golf', 96) + `<div class="t28" style="margin-top:12px">Mini Golf</div>` + q('Fewest shots wins', 't14', 'margin-top:4px') + `<div class="t14" style="margin-top:8px">Your best: <b>8 shots</b></div>`, 'align-items:center;margin-top:-32px') +
  col(8, q('Holes') + seg(c, ['3', '6', '9'], 0), 'margin-top:24px') +
  col(16, btn('Play a Friend', 'brand') + btn('Find an Opponent', 'main'), 'margin-top:24px') +
  col(8, q('Practise against the CPU') + seg(c, ['Easy', 'Medium', 'Hard'], 1), 'margin-top:24px'));
// ---------- 4 quick match / searching ----------
const quick = (c, wide) => {
  const on = ['pool', 'cup', 'four', 'hunt', 'golf'], size = wide ? 112 : 64, cw = wide ? 144 : 80;
  const pick = g => col(8, `<div style="position:relative;padding:4px;border:3px solid ${on.includes(g) ? c.accent : 'transparent'};border-radius:20px">${tile(g, size)}${on.includes(g) ? `<div class="row" style="position:absolute;right:-4px;top:-4px;width:24px;height:24px;justify-content:center;border-radius:50%;background:${c.accent};color:${c.onAccent};border:3px solid ${c.edge}">${svg(tick, 12)}</div>` : ''}</div><span class="t12" style="white-space:nowrap">${G[g][0]}</span>`, `align-items:center;width:${cw}px`);
  const body = `<div style="display:flex;flex-wrap:wrap;gap:${wide ? '24px 16px' : '12px 12px'}">${POP.map(pick).join('')}</div>`;
  const right = btn('Select all', '', 'height:44px;font-size:16px;padding:0 12px');
  return sub(c, wide, 'Quick Match', body, wide ? 1424 : 358, right) + (wide ? at(760, 468, 400, btn('Find a Match · 5 games', 'main', 'width:400px')) : at(16, 772, 358, btn('Find a Match · 5 games', 'main', 'width:358px')));
};
const searching = (c, wide) => popup(c, wide, quick(c, wide), col(0,
  `<div class="t28">Finding a match</div>` + q('3 people waiting', 't16', 'margin-top:4px') +
  row(8, ['pool', 'cup', 'four', 'hunt', 'golf'].map(g => tile(g, 48)).join(''), 'margin-top:24px') +
  `<div class="t40" style="margin-top:24px">0:08</div>` + `<div style="align-self:stretch;margin-top:12px">${bar(c, 30)}</div>` +
  btn('Cancel', '', 'align-self:stretch;margin-top:24px'), 'align-items:center'));
// ---------- 5 join code ----------
const join = (c, wide) => sub(c, wide, 'Join with Code', card(col(0,
  `<div class="t20">Got a code?</div>` + q('Type the 4 letters your friend sent', 't14', 'margin-top:4px') +
  row(12, ['K', 'T', '7', ''].map((l, i) => `<div class="row t40" style="justify-content:center;width:64px;height:72px;border-radius:16px;border:3px solid ${i === 3 ? c.accent : c.edge};background:${c.well}">${l}</div>`).join(''), 'margin:24px 0') +
  btn('Join', 'main', 'align-self:stretch'), 'align-items:center'), 'padding:16px'), wide ? 480 : 358);
// ---------- 6 lobby ----------
const player = (c, k, n, lv, f, state) => card(col(0, av(c, k, n, 64) + `<div class="t20" style="margin-top:12px">${n}</div>` + q('Level ' + lv, 't14', 'margin-top:4px') + `<div style="margin-top:8px">${flairs(f)}</div><div class="t14" style="margin-top:12px;color:${state === 'Ready' ? c.good : c.quiet}">${state}</div>`, 'align-items:center'), `flex:1;border-color:${c[k]}`);
const lobby = (c, wide) => sub(c, wide, 'Lobby', col(16,
  card(row(8, col(4, q('Room code') + `<div class="t40" style="letter-spacing:4px">KT7Q</div>`) + sp + btn('Copy', '', 'padding:0 16px') + btn('Invite', 'brand', 'padding:0 16px'))) +
  row(16, player(c, 'you', 'Alex', 12, ['silver', 'g:golf', 'streak'], 'Not ready') + player(c, 'opp', 'Sam', 14, ['silver', 'g:cup'], 'Ready'), 'align-items:stretch') +
  card(row(12, tile('golf', 56) + col(4, '<div class="t20">Mini Golf</div>' + q('Fewest shots wins')) + sp + btn('Change', '', 'height:44px;font-size:16px;padding:0 16px')) + col(8, q('Holes') + seg(c, ['3', '6', '9'], 0), 'margin-top:16px')) +
  btn('Ready', 'main')), wide ? 560 : 358);
// ---------- 7 friends ----------
const friends = [['Sam', 'good', ['silver', 'g:cup'], 'Online', 'You 5 · Sam 3'], ['Priya', 'brand', ['gold', 'trophy', 'supporter'], 'Online', 'You 2 · Priya 4'], ['Leo', 'opp', ['bronze'], 'In a match', 'You 1 · Leo 1'], ['Mia', 'you', ['gold', 'g:chess'], 'Online', 'You 0 · Mia 2'], ['Noah', 'accent', ['bronze', 'founder'], 'Offline', 'You 6 · Noah 2'], ['Zara', 'good', ['silver'], 'Offline', 'No matches yet']];
const fcard = (c, [n, k, f, s, r]) => card(row(12, `<div style="opacity:${s === 'Offline' ? .5 : 1}">${av(c, k, n)}</div>` + col(4, tag(n, f) + `<div class="t14" style="color:${s === 'Online' ? c.good : c.quiet}">${s}</div>` + q(r)) + sp + (s === 'Online' ? btn('Invite', 'main', 'height:44px;font-size:16px;padding:0 16px') : '')));
const socialF = (c, wide) => tabbed(c, wide, 1, col(16, seg(c, ['Friends', 'Leaderboard'], 0) + btn('Invite Friends', 'brand') +
  `<div style="display:grid;grid-template-columns:repeat(${wide ? 2 : 1},1fr);gap:16px">${friends.slice(0, wide ? 6 : 4).map(f => fcard(c, f)).join('')}</div>`));
// ---------- 8 leaderboard ----------
const lb = [['Priya', 'brand', ['gold', 'trophy', 'supporter'], '2,140'], ['Mia', 'you', ['gold', 'g:chess'], '1,870'], ['Sam', 'good', ['silver', 'g:cup'], '1,320'], ['Noah', 'accent', ['bronze', 'founder'], '980'], ['Leo', 'opp', ['bronze'], '610'], ['Zara', 'good', ['silver'], '450'], ['Ivy', 'brand', ['bronze'], '300'], ['Omar', 'opp', [], '210'], ['Finn', 'good', [], '180']];
const lrow = (c, i, [n, k, f, x], me) => row(12, `<div class="t20" style="width:24px;text-align:center">${i}</div>` + av(c, k, n) + tag(me ? 'You' : n, f) + sp + `<div class="col" style="align-items:flex-end;gap:4px"><span class="t20">${x}</span>${q('XP', 't12')}</div>`, `height:56px;padding:0 12px;border-radius:16px;background:${c.card};border:3px solid ${me ? c.you : c.edge}`);
const board = (c, wide) => { const game_ = `<div class="row" style="justify-content:space-between;height:44px;padding:0 16px;border:3px solid ${c.edge};border-radius:16px;background:${c.card};font:16px FO;${wide ? 'width:240px' : ''}">All games<span style="transform:rotate(90deg)">${svg(next, 16)}</span></div>`;
  const filt = wide ? row(16, seg(c, ['Friends', 'Everyone'], 0, false) + seg(c, ['Today', 'This Week', 'All Time'], 1, false) + sp + game_) : col(8, seg(c, ['Friends', 'Everyone'], 0) + seg(c, ['Today', 'This Week', 'All Time'], 1) + game_);
  return tabbed(c, wide, 1, col(16, seg(c, ['Friends', 'Leaderboard'], 1) + filt + col(8, lb.slice(0, wide ? 9 : 5).map((p, i) => lrow(c, i + 1, p, false)).join('')))) +
    at(wide ? 480 : 16, wide ? 862 : 701, wide ? 960 : 358, lrow(c, 23, ['Alex', 'you', ['silver', 'g:golf', 'streak'], '140'], true)); };
// ---------- 9 profile ----------
const levelCard = c => card(row(12, av(c, 'you', 'Alex', 64) + col(4, tag('Alex', ['silver', 'g:golf', 'streak'], 't28') + q('Level 12'))) + `<div style="margin-top:16px">${bar(c, 43)}</div>` + q('140 of 325 XP to level 13', 't14', 'margin-top:8px') + row(8, btn('Personalise', '', 'height:44px;font-size:16px;padding:0 16px') + sp + btn('Levels', 'main', 'height:44px;font-size:16px;padding:0 16px'), 'margin-top:12px'));
const stat = (c, v, l, k) => col(4, `<div class="t28" ${k ? `style="color:${c[k]}"` : ''}>${v}</div>` + q(l, 't12'), 'flex:1;align-items:center');
const stats = c => card(row(8, '<div class="t20">All matches</div>' + sp + '<div class="t20">86</div>') + col(4, q('Against people') , 'margin-top:12px') + row(8, stat(c, '34', 'WON') + stat(c, '21', 'LOST') + stat(c, '62%', 'WIN RATE', 'good'), 'margin-top:4px') + col(4, q('Against the CPU'), 'margin-top:12px') + row(8, stat(c, '22', 'WON') + stat(c, '9', 'LOST') + stat(c, '71%', 'WIN RATE', 'good'), 'margin-top:4px'));
const records = (c, n, bare) => col(12, (bare ? '' : '<div class="t20">By game</div>') + card(col(12, [['golf', '12 - 7', '5 - 2'], ['cup', '8 - 4', '3 - 1'], ['chess', '3 - 5', '6 - 4'], ['pool', '6 - 3', '2 - 0'], ['hunt', '3 - 2', '4 - 1'], ['four', '2 - 0', '2 - 1']].slice(0, n).map(([g, p, k]) => row(12, tile(g, 44) + col(4, `<div class="t16" style="font-family:FO">${G[g][0]}</div>` + q(`People ${p} · CPU ${k}`))), ).join(''))));
const recent = (c, n) => col(12, '<div class="t20">Recent matches</div>' + card(col(12, [['golf', 'Won against Sam', 'good'], ['cup', 'Lost to Priya', 'opp'], ['chess', 'Won against CPU', 'good'], ['pool', 'Won against Leo', 'good'], ['hunt', 'Lost to Mia', 'opp'], ['four', 'Won against CPU', 'good']].slice(0, n).map(([g, t, k]) => row(12, tile(g, 44) + col(4, `<div class="t16" style="font-family:FO">${G[g][0]}</div><div class="t14" style="color:${c[k]}">${t}</div>`))).join(''))));
const profile = (c, wide) => tabbed(c, wide, 2, wide ? row(24, col(24, levelCard(c) + stats(c), 'width:448px') + `<div style="width:364px">${records(c, 6)}</div><div style="width:364px">${recent(c, 6)}</div>`, 'align-items:flex-start') : col(16, levelCard(c) + stats(c) + seg(c, ['By game', 'Recent'], 0) + records(c, 2, true)), 1224);
// ---------- 10 levels ----------
const medals = [[5, 'bronze'], [10, 'silver'], [20, 'gold'], [35, 'platinum'], [50, 'diamond'], [75, 'ruby'], [100, 'legend']];
const lv = (c, n) => { const m = medals.find(a => a[0] === n), now = n === 12; return row(8, `<div style="font:16px FO;width:80px">Level ${n}</div>` + (m ? flair(m[1], 24) + `<span class="t14">${names[m[1]]}</span>` : now ? `<span class="t12" style="color:${c.you}">YOU ARE HERE</span>` : '') + sp + `<span class="t14 ${n < 12 ? '' : 'quiet'}">${n === 100 ? 'Top level' : (50 + 25 * (n - 1)).toLocaleString('en-GB') + ' XP'}</span>` + `<div style="width:16px;color:${c.good}">${n < 12 ? svg(tick, 16) : ''}</div>`, `height:36px;padding:0 8px;border-radius:16px;${now ? `border:3px solid ${c.you};` : ''}${m ? `background:${c.well}` : ''}`); };
const levels = (c, wide) => { const rg = (a, b) => col(4, Array.from({ length: b - a + 1 }, (_, i) => lv(c, a + i)).join(''), 'flex:1');
  const thumb = `<div style="width:8px;border-radius:8px;background:${c.well};position:relative;flex:none"><div style="position:absolute;top:8%;height:14%;width:8px;border-radius:8px;background:${c.line}"></div></div>`;
  return popup(c, wide, profile(c, wide), row(8, '<div class="t28">Levels</div>' + sp + ibtn(c, shut)) + q('XP shown is what it takes to reach the next level', 't14', 'margin-top:4px') +
    row(0, medals.map(([n, m]) => col(4, flair(m, wide ? 48 : 36) + q(n, 't12'), 'align-items:center;flex:1')).join(''), 'margin:16px 0') +
    row(wide ? 16 : 8, (wide ? rg(8, 20) + rg(21, 33) : rg(9, 20)) + thumb, 'align-items:stretch'), 720); };
// ---------- 11 personalise ----------
const owned = ['bronze', 'silver', 'g:golf', 'g:cup', 'streak', 'founder'];
const locked = [['g:chess', 'Chess fan', '18 of 25'], ['gold', 'Gold', 'Level 12 of 20'], ['trophy', 'Champion', '34 of 100 wins'], ['explorer', 'Explorer', '11 of 17 games'], ['robot', 'CPU Crusher', '2 of 5 games'], ['perfect', 'Card Ace', '3 of 10'], ['platinum', 'Platinum', 'Level 35'], ['diamond', 'Diamond', 'Level 50'], ['ruby', 'Ruby', 'Level 75'], ['legend', 'Legend', 'Level 100'], ['supporter', 'Supporter', 'In the Shop']];
const fname = f => names[f] || (f === 'g:golf' ? 'Golf fan' : 'Cup Pong fan');
const personalise = (c, wide) => {
  const preview = card(row(12, av(c, 'you', 'Alex', 64) + col(4, q('How others see you', 't12') + tag('Alex', ['silver', 'g:golf'], 't28'))));
  const slots = row(16, [['1st', 'silver'], ['2nd', 'g:golf'], ['3rd', null]].map(([n, f], i) => col(8, `<div class="row" style="justify-content:center;height:64px;border-radius:16px;border:3px ${f ? 'solid' : 'dashed'} ${i === 2 ? c.accent : c.line};background:${c.well};position:relative">${f ? flair(f, 48) + `<div class="row quiet" style="position:absolute;right:4px;top:4px">${svg(shut, 12)}</div>` : '<span class="t28 quiet">+</span>'}</div><div class="t14" style="text-align:center">${n}</div>`, 'flex:1')).join(''), 'align-items:stretch');
  const hint = q('Tap a box, then a flair. Drag to swap. Empty is fine.', 't14');
  const cell = (f, n, s, lock) => col(4, `<div style="${lock ? 'filter:grayscale(1);opacity:.5' : ''}">${flair(f, 44)}</div><div class="t12" style="margin-top:4px;white-space:nowrap">${n}</div>${q(s, 't12', 'white-space:nowrap')}`, `align-items:center;padding:8px 4px;border-radius:16px;background:${c.card};border:3px solid ${['silver', 'g:golf'].includes(f) ? c.accent : c.edge}`);
  const grid = (cols) => `<div style="display:grid;grid-template-columns:repeat(${cols},1fr);gap:8px">${owned.map(f => cell(f, fname(f), ['silver', 'g:golf'].includes(f) ? 'Showing' : 'Owned', false)).join('') + locked.slice(0, cols === 3 ? 3 : 14).map(([f, n, s]) => cell(f, n, s, true)).join('')}</div>`;
  const shop = btn('More in the Shop', 'brand');
  if (wide) return sub(c, wide, 'Personalise', row(24, col(16, preview + slots + hint + shop, 'width:400px') + col(12, '<div class="t20">Your flairs</div>' + grid(5), 'flex:1'), 'align-items:flex-start'), 1120);
  return sub(c, wide, 'Personalise', col(12, preview + slots + col(4, '<div class="t20">Your flairs</div>' + q('Tap a box, then a flair. Drag to swap.')) + grid(3)), 358) + at(16, 772, 358, btn('More in the Shop', 'brand', 'width:358px'));
};
// ---------- 12 settings / 13 reset ----------
const line_ = (c, t, on) => row(12, `<span class="t16">${t}</span>${sp}${typeof on === 'boolean' ? sw(c, on) : on}`, 'height:44px');
const settings = (c, wide) => {
  const look = card(col(8, '<div class="t16">Theme</div>' + seg(c, ['Dark', 'Light', 'Same as device'], c.bg === '#1A1130' ? 0 : 1)) + line_(c, 'Sound', true) + line_(c, 'Music', false) + line_(c, 'Vibration', true) + line_(c, 'Less movement', false) + line_(c, 'Colour-blind symbols', false));
  const play = card(col(8, '<div class="t16">Who can invite me</div>' + seg(c, ['Everyone', 'Friends', 'Nobody'], 0)) + line_(c, 'Show me on leaderboards', true) + line_(c, 'Quick messages from opponents', true) + line_(c, 'How to Play popups', btn('Show again', '', 'height:44px;font-size:16px;padding:0 16px;box-shadow:none')));
  const reset = btn(`Reset all progress ${row(4, robux() + '49')}`, '', `color:${c.opp}`);
  return tabbed(c, wide, 3, wide ? row(24, `<div style="flex:1">${look}</div>` + col(24, play + reset, 'flex:1'), 'align-items:flex-start') : col(16, look + play + reset));
};
const reset = (c, wide) => popup(c, wide, settings(c, wide),
  row(8, '<div class="t28">Reset progress?</div>' + sp + ibtn(c, shut)) +
  col(4, `<div class="t16" style="font-family:FO;color:${c.opp}">This goes</div>` + '<div class="t14">Level, XP, records, bests, match history, earned flairs and leaderboard places</div>', 'margin-top:16px') +
  col(4, `<div class="t16" style="font-family:FO;color:${c.good}">This stays</div>` + '<div class="t14">Everything you bought, favourites and settings</div>', 'margin-top:16px') +
  q('A copy is kept for 7 days, so you can undo once, free.', 't14', 'margin-top:16px') +
  col(8, q('Type RESET to carry on') + `<div class="row t20" style="height:52px;padding:0 16px;border-radius:16px;border:3px solid ${c.edge};background:${c.well};letter-spacing:4px">RESET</div>`, 'margin-top:16px') +
  col(16, btn(`Reset for ${row(4, robux() + '49')}`, '', `background:${c.opp};color:${c.bg === '#1A1130' ? c.onAccent : '#FFFFFF'}`) + btn('Keep my progress'), 'margin-top:24px'));
// ---------- 14 shop ----------
const price = (c, p) => btn(row(4, robux() + p), 'main', 'height:44px;font-size:16px;padding:0 8px;flex:1');
const tryb = btn('Try', '', 'height:44px;font-size:16px;padding:0 12px');
const sample = (b, k, a) => `<div class="row" style="height:56px;border-radius:16px;background:${b};justify-content:center;gap:8px;border:3px solid #241640"><div style="width:40px;height:32px;border-radius:8px;background:${k};border:3px solid #241640"></div><div style="width:40px;height:16px;border-radius:8px;background:${a};border:3px solid #241640"></div></div>`;
const disc = f => `<circle r="14" fill="${f}" stroke="#241640" stroke-width="3"/>`;
const pic = (b, body) => `<div class="row" style="height:56px;border-radius:16px;background:${b};justify-content:center;border:3px solid #241640"><svg width="120" height="48" viewBox="-60 -24 120 48">${body}</svg></div>`;
const item = (c, s, n, p) => card(col(8, s + `<div class="t16" style="font-family:FO;white-space:nowrap">${n}</div>` + row(8, tryb + price(c, p))), 'padding:16px 12px');
const shop = (c, wide) => {
  const supporter = card(row(12, flair('supporter', 64) + col(4, '<div class="t20">Supporter pass</div>' + q('Supporter flair, 4 app themes, a message pack'), 'flex:1')) + row(12, tryb + price(c, 149), 'margin-top:12px'), `border-color:${c.accent}`);
  const themes = [['Midnight', '#0b1026', '#1c2550', '#7aa2ff'], ['Ocean', '#06454f', '#0d6b73', '#6ff0d8'], ['Candy', '#ffd6ec', '#ffffff', '#ff5d9e'], ['Forest', '#16301f', '#2a5236', '#b7e36b']].map(([n, b, k, a]) => item(c, sample(b, k, a), n, 49));
  const styles = [item(c, pic('#e9d3a8', `<g transform="translate(-24 0)">${disc('#fff8e6')}</g><g transform="translate(24 0)">${disc('#7a4a2b')}</g>`), 'Chess set', 79), item(c, pic('#8d5a34', [-28, 28].map((x, i) => `<path d="M${x - 16} -16 H${x + 16} L${x + 10} 20 H${x - 10} Z" fill="${i ? '#7b4df0' : '#2fc4b2'}" stroke="#241640" stroke-width="3"/>`).join('')), 'Cups', 79), item(c, pic('#7a2f8f', `<g transform="translate(-20 0)">${disc('#ffd23f')}</g><path d="M0 14 L48 -14" stroke="#f0b45c" stroke-width="6" stroke-linecap="round"/>`), 'Pool table', 79), item(c, pic('#241640', [-24, 0, 24].map((x, i) => `<rect x="${x - 10}" y="-18" width="20" height="36" rx="4" fill="${['#4b93ff', '#ff86b8', '#ffd84d'][i]}" stroke="#fff" stroke-width="2"/>`).join('')), 'Card backs', 79), item(c, pic('#4fd6b8', `<g transform="translate(-24 0)">${disc('#ff86b8')}</g><g transform="translate(24 0)">${disc('#b08cff')}</g>`), 'Disc set', 79)];
  const extras = [item(c, pic('#2a1e4c', [-36, -12, 12, 36].map((x, i) => `<rect x="${x - 5}" y="${-12 + (i % 2) * 14}" width="10" height="10" rx="2" fill="${['#ffd84d', '#5aa5ff', '#ff7d70', '#4fd68a'][i]}"/>`).join('')), 'Win effect', 49), item(c, pic('#ffffff', `<rect x="-40" y="-18" width="80" height="30" rx="12" fill="#5aa5ff" stroke="#241640" stroke-width="3"/><path d="M-24 10 L-28 22 L-10 12" fill="#5aa5ff"/><text y="2" text-anchor="middle" style="font:16px FO" fill="#241640">GG!</text>`), 'Message pack', 39)];
  const sec = (t, l, n) => col(12, `<div class="t20">${t}</div><div style="display:grid;grid-template-columns:repeat(${n},1fr);gap:16px">${l.join('')}</div>`);
  if (wide) return sub(c, wide, 'Shop', row(24, `<div style="width:352px">${supporter}</div>` + col(24, sec('App themes', themes, 4) + sec('Game styles', styles, 4) + sec('Extras', extras, 4), 'flex:1'), 'align-items:flex-start'), 1280);
  return sub(c, wide, 'Shop', `<div style="height:${844 - 126}px;overflow:hidden">${col(24, supporter + sec('App themes', themes, 2) + sec('Game styles', styles, 2))}</div>`, 358);
};
// ---------- 15 loading ----------
const loading = (c, wide) => dots() + `<div class="col" style="position:absolute;inset:0;align-items:center;justify-content:center">${tile('logo', wide ? 224 : 176)}<div class="t40" style="margin-top:32px">Quick Play Games</div>${q('Quick 1v1 minigames', 't16', 'margin-top:4px')}<div style="width:240px;margin-top:32px">${bar(c, 60)}</div>${q('Loading', 't12', 'margin-top:8px')}</div>`;

const screens = { home, 'all-games': all, 'game-page': game, 'quick-match': quick, 'quick-searching': searching, 'join-code': join, lobby, 'social-friends': socialF, 'social-leaderboard': board, profile, levels, personalise, settings, reset, shop, loading };
module.exports = { screens };
if (require.main === module) { const a = process.argv.slice(2); render(a.length ? Object.fromEntries(a.map(n => [n, screens[n]])) : screens); }
