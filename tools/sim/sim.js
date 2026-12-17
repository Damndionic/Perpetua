// The Perpetua simulator's page side: runs the Lua engine (wasmoon), draws its display list on a canvas with the
// addon's real fonts and textures, and feeds it mouse, keyboard, typing, menus and the side panel's controls.
"use strict";

const $ = (s) => document.querySelector(s);
const canvas = $("#screen");
const ctx = canvas.getContext("2d");
const measureCanvas = document.createElement("canvas").getContext("2d");
const store = {
  get(k) { try { return localStorage.getItem(k); } catch { return null; } },
  set(k, v) { try { localStorage.setItem(k, v); } catch { /* private window */ } },
  del(k) { try { localStorage.removeItem(k); } catch { /* ignore */ } },
};

let lua = null, factory = null, F = {}, frame = null, zoom = parseFloat(store.get("perpetua-sim-zoom") || "1") || 1;
let screenW = 1280, screenH = 800, speed = 1, booting = false;
const fontFamilies = {};

// ---------- fonts ----------

function familyFor(file) {
  if (!file) return '"Trebuchet MS", sans-serif';
  const base = file.replace(/\\/g, "/").split("/").pop().replace(/\.(ttf|otf)$/i, "");
  if (fontFamilies[base]) return `"${fontFamilies[base]}"`;
  if (/FRIZQT/i.test(base)) return '"Friz Quadrata TT", "Friz Quadrata", "Trebuchet MS", sans-serif';
  if (/ARIALN/i.test(base)) return '"Arial Narrow", "Liberation Sans Narrow", Arial, sans-serif';
  if (/MORPHEUS/i.test(base)) return 'Georgia, serif';
  if (/SKURRI/i.test(base)) return 'Impact, sans-serif';
  return '"Trebuchet MS", sans-serif';
}
function cssFont(file, size, flags) {
  const fam = familyFor(file);
  const italic = /Italic/i.test(file || "") ? "italic " : "";
  return `${italic}${size}px ${fam}`;
}
async function loadFonts(index) {
  const loads = [];
  for (const f of index) {
    if (!/\.(ttf|otf)$/i.test(f)) continue;
    const base = f.split("/").pop().replace(/\.(ttf|otf)$/i, "");
    const fam = "sim-" + base;
    const face = new FontFace(fam, `url(/addon/${f.split("/").map(encodeURIComponent).join("/")})`, /Italic/i.test(base) ? { style: "italic" } : {});
    loads.push(face.load().then((ff) => { document.fonts.add(ff); fontFamilies[base] = fam; }).catch(() => {}));
  }
  await Promise.all(loads);
}

// ---------- WoW text markup ----------

const markupCache = new Map();
function parseMarkup(text) {
  let hit = markupCache.get(text);
  if (hit) return hit;
  const out = [];
  const colors = [];
  let link = null, buf = "";
  const flush = () => { if (buf) { out.push({ k: "t", s: buf, c: colors.length ? colors[colors.length - 1] : null, link }); buf = ""; } };
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (ch === "\n") { flush(); out.push({ k: "n" }); continue; }
    if (ch !== "|" || i + 1 >= text.length) { buf += ch; continue; }
    const nx = text[i + 1];
    if (nx === "|") { buf += "|"; i++; continue; }
    if (nx === "c" && /^[0-9a-fA-F]{8}$/.test(text.substr(i + 2, 8))) {
      flush();
      const hex = text.substr(i + 4, 6);
      colors.push([parseInt(hex.substr(0, 2), 16) / 255, parseInt(hex.substr(2, 2), 16) / 255, parseInt(hex.substr(4, 2), 16) / 255]);
      i += 9; continue;
    }
    if (nx === "r") { flush(); colors.pop(); i++; continue; }
    if (nx === "n") { flush(); out.push({ k: "n" }); i++; continue; }
    if (nx === "T") {
      const end = text.indexOf("|t", i + 2);
      if (end < 0) { buf += ch; continue; }
      flush();
      const parts = text.substring(i + 2, end).split(":");
      out.push({ k: "i", path: parts[0], h: parseFloat(parts[1]) || 0, w: parseFloat(parts[2]) || 0, tex: parts.slice(5).map(Number) });
      i = end + 1; continue;
    }
    if (nx === "H") {
      const end = text.indexOf("|h", i + 2);
      if (end < 0) { buf += ch; continue; }
      flush();
      link = text.substring(i + 2, end);
      i = end + 1; continue;
    }
    if (nx === "h") { flush(); link = null; i++; continue; }
    if (nx === "A") { const end = text.indexOf("|a", i + 2); if (end >= 0) { flush(); i = end + 1; continue; } }
    if (nx === "K") { const end = text.indexOf("|k", i + 2); if (end >= 0) { i = end + 1; continue; } }
    buf += ch;
  }
  flush();
  if (markupCache.size > 5000) markupCache.clear();
  markupCache.set(text, out);
  return out;
}

const widthCache = new Map();
function textWidth(font, s) {
  const key = font + "\u0001" + s;
  let w = widthCache.get(key);
  if (w === undefined) {
    measureCanvas.font = font;
    w = measureCanvas.measureText(s).width;
    if (widthCache.size > 40000) widthCache.clear();
    widthCache.set(key, w);
  }
  return w;
}

// Lay out text the way WoW does closely enough: wrap at spaces (or anywhere with non-space wrap), |n and \n break
// lines, inline |T textures take their size. maxW < 0: no limit.
const layoutCache = new Map();
function layout(text, file, size, maxW, wrap, nsw, spacing, maxLines, indent) {
  const key = [text, file, size, maxW, wrap, nsw, spacing, maxLines, indent].join("\u0002");
  let L = layoutCache.get(key);
  if (L) return L;
  const font = cssFont(file, size);
  const tokens = parseMarkup(text);
  const lines = [];
  let line = { segs: [], w: 0 };
  const limit = wrap && maxW > 0 ? maxW : Infinity;
  let indentW = 0;
  const newLine = () => {
    // trailing spaces don't count
    const segs = line.segs;
    while (segs.length && segs[segs.length - 1].k === "t" && /^\s+$/.test(segs[segs.length - 1].s)) { line.w -= segs[segs.length - 1].w; segs.pop(); }
    lines.push(line);
    line = { segs: [], w: indent && lines.length ? indentW : 0 };
  };
  const push = (seg) => { seg.x = line.w; line.segs.push(seg); line.w += seg.w; };
  for (const t of tokens) {
    if (t.k === "n") { newLine(); continue; }
    if (t.k === "i") {
      const h = t.h > 0 ? t.h : size, w = t.w > 0 ? t.w : h;
      if (line.w + w > limit && line.segs.length) newLine();
      push({ k: "i", w, h, path: t.path, tex: t.tex });
      continue;
    }
    const pieces = t.s.match(/\s+|[^\s]+/g) || [];
    for (let p of pieces) {
      const space = /^\s+$/.test(p);
      let w = textWidth(font, p);
      if (space) {
        if (line.segs.length === 0 && lines.length > 0) continue; // no leading spaces on wrapped lines
        push({ k: "t", s: p, w, c: t.c, link: t.link });
        continue;
      }
      if (line.w + w > limit && line.segs.length) {
        if (!indentW && indent && lines.length === 0) indentW = Math.min(line.segs[0] ? line.segs[0].w + 6 : 0, limit / 3);
        newLine();
      }
      // A word longer than the line: split it (non-space wrap, or nothing else would fit).
      while (w > limit && p.length > 1) {
        let n = p.length - 1;
        while (n > 1 && textWidth(font, p.slice(0, n)) + line.w > limit) n--;
        const part = p.slice(0, n);
        push({ k: "t", s: part, w: textWidth(font, part), c: t.c, link: t.link });
        newLine();
        p = p.slice(n);
        w = textWidth(font, p);
      }
      push({ k: "t", s: p, w, c: t.c, link: t.link });
    }
  }
  if (line.segs.length || lines.length === 0) lines.push(line);
  let truncatedLines = false;
  if (maxLines > 0 && lines.length > maxLines) { lines.length = maxLines; truncatedLines = true; }
  let w = 0;
  for (const l of lines) { if (l.w > w) w = l.w; }
  const n = text === "" ? 0 : lines.length;
  const h = n === 0 ? 0 : n * size + (n - 1) * spacing;
  L = { lines, w, h, n, font, truncatedLines };
  if (layoutCache.size > 8000) layoutCache.clear();
  layoutCache.set(key, L);
  return L;
}

// Called by the engine for GetStringWidth / GetStringHeight and font string sizes.
function jsMeasure(file, size, flags, text, width, wrap, nsw, spacing, maxLines, indent) {
  const L = layout(String(text), file, size, width, !!wrap, !!nsw, spacing || 0, maxLines || 0, !!indent);
  return `${L.w.toFixed(3)} ${L.h.toFixed(3)} ${L.n}`;
}

// ---------- textures ----------

const images = new Map(); // url -> { img, ok }
let redrawSoon = false;
function decodeTGA(buf) {
  const d = new DataView(buf);
  const idLen = d.getUint8(0), cmapType = d.getUint8(1), type = d.getUint8(2);
  const cmapLen = d.getUint16(5, true), cmapDepth = d.getUint8(7);
  const w = d.getUint16(12, true), h = d.getUint16(14, true), bpp = d.getUint8(16), desc = d.getUint8(17);
  let p = 18 + idLen + (cmapType ? cmapLen * (cmapDepth >> 3) : 0);
  const px = bpp >> 3;
  const out = new Uint8ClampedArray(w * h * 4);
  const bytes = new Uint8Array(buf);
  const rle = type === 10 || type === 11;
  const gray = type === 3 || type === 11;
  let i = 0;
  const put = (o) => {
    if (gray) { out[i] = out[i + 1] = out[i + 2] = bytes[o]; out[i + 3] = px === 2 ? bytes[o + 1] : 255; }
    else { out[i] = bytes[o + 2]; out[i + 1] = bytes[o + 1]; out[i + 2] = bytes[o]; out[i + 3] = px === 4 ? bytes[o + 3] : 255; }
    i += 4;
  };
  if (!rle) { for (let n = 0; n < w * h; n++) { put(p); p += px; } }
  else {
    while (i < out.length) {
      const hdr = bytes[p++];
      const count = (hdr & 0x7f) + 1;
      if (hdr & 0x80) { for (let n = 0; n < count; n++) put(p); p += px; }
      else { for (let n = 0; n < count; n++) { put(p); p += px; } }
    }
  }
  // origin bottom-left unless bit 5 set: flip rows
  if (!(desc & 0x20)) {
    const row = w * 4, tmp = new Uint8ClampedArray(row);
    for (let y = 0; y < h >> 1; y++) {
      const a = y * row, b = (h - 1 - y) * row;
      tmp.set(out.subarray(a, a + row)); out.copyWithin(a, b, b + row); out.set(tmp, b);
    }
  }
  const c = document.createElement("canvas");
  c.width = w; c.height = h;
  c.getContext("2d").putImageData(new ImageData(out, w, h), 0, 0);
  return c;
}
function textureURL(path) {
  if (path === null || path === undefined) return null;
  if (typeof path === "number" || /^\d+$/.test(String(path))) return "/icon/name/inv_misc_questionmark";
  let p = String(path);
  if (p.startsWith("sim/item/")) return "/icon/item/" + p.slice(9);
  if (p.startsWith("sim:") || p.startsWith("atlas:")) return null;
  p = p.replace(/\//g, "\\");
  const lower = p.toLowerCase();
  const tf = p.match(/^Interface\\TalentFrame\\([A-Za-z]+)-(TopLeft|TopRight|BottomLeft|BottomRight)/i);
  if (tf) return "/talentbg/" + tf[1] + "/" + tf[2];
  if (lower.startsWith("interface\\icons\\")) return "/icon/name/" + lower.slice(16).replace(/\.(blp|tga|png|jpg)$/, "");
  const m = p.match(/^Interface\\AddOns\\Perpetua\\(.*)$/i);
  if (m) {
    let rel = m[1].replace(/\\/g, "/");
    if (!/\.\w+$/.test(rel)) rel += ".tga";
    return "/addon/" + rel.split("/").map(encodeURIComponent).join("/");
  }
  return null;
}
// A talent tree piece: cut from the tree's whole picture (300 x 331) the way the game's four files split it
// (256 + 64 wide, 256 + 128 tall), so the addon's texture coordinates land where they would in game.
const TALENT_PIECES = { TopLeft: [0, 0, 256, 256], TopRight: [256, 0, 64, 256], BottomLeft: [0, 256, 256, 128], BottomRight: [256, 256, 64, 128] };
function talentPiece(url, e) {
  const [, name, piece] = url.match(/^\/talentbg\/([A-Za-z]+)\/(\w+)$/);
  const [x, y, w, h] = TALENT_PIECES[piece];
  const img = new Image();
  img.onload = () => {
    const c = document.createElement("canvas"); c.width = w; c.height = h;
    c.getContext("2d").drawImage(img, x, y, w, h, 0, 0, w, h);
    e.img = c; e.ok = true; redrawSoon = true;
  };
  img.onerror = () => { e.failed = true; };
  img.src = "/talentbg/" + name + ".jpg";
}
function getImage(url) {
  let e = images.get(url);
  if (e) return e.ok ? e.img : null;
  e = { ok: false, img: null };
  images.set(url, e);
  if (url.startsWith("/talentbg/")) { talentPiece(url, e); return null; }
  if (/\.tga$/i.test(url)) {
    fetch(url).then((r) => (r.ok ? r.arrayBuffer() : Promise.reject())).then((b) => { e.img = decodeTGA(b); e.ok = true; redrawSoon = true; }).catch(() => { e.failed = true; });
  } else {
    const img = new Image();
    img.onload = () => { e.img = img; e.ok = true; redrawSoon = true; };
    img.onerror = () => { e.failed = true; if (url.startsWith("/icon/") && !url.endsWith("questionmark")) { const q = getImage("/icon/name/inv_misc_questionmark"); if (q) { e.img = q; e.ok = true; } redrawSoon = true; } };
    img.src = url;
  }
  return null;
}
const tintCache = new Map();
function tinted(img, color) {
  if (!color || (color[0] >= 0.999 && color[1] >= 0.999 && color[2] >= 0.999)) return img;
  const key = color.slice(0, 3).map((x) => x.toFixed(3)).join(",");
  let m = tintCache.get(img);
  if (!m) { m = new Map(); tintCache.set(img, m); }
  let c = m.get(key);
  if (c) return c;
  c = document.createElement("canvas");
  c.width = img.width; c.height = img.height;
  const g = c.getContext("2d");
  g.drawImage(img, 0, 0);
  g.globalCompositeOperation = "multiply";
  g.fillStyle = `rgb(${color[0] * 255},${color[1] * 255},${color[2] * 255})`;
  g.fillRect(0, 0, c.width, c.height);
  g.globalCompositeOperation = "destination-in";
  g.drawImage(img, 0, 0);
  m.set(key, c);
  return c;
}
const CLASS_GRID = [["WARRIOR", "MAGE", "ROGUE", "DRUID"], ["HUNTER", "SHAMAN", "PRIEST", "WARLOCK"], ["PALADIN", "", "", ""]];
function classFromCoords(l, r, t, b) {
  const cx = (l + r) / 2, cy = (t + b) / 2;
  const row = CLASS_GRID[Math.floor(cy * 4)] || [];
  return (row[Math.floor(cx * 4)] || "").toLowerCase();
}

function rgba(c, a) { return `rgba(${Math.round(c[0] * 255)},${Math.round(c[1] * 255)},${Math.round(c[2] * 255)},${(c[3] === undefined ? 1 : c[3]) * (a === undefined ? 1 : a)})`; }

// The Blizzard textures the addon uses, drawn as shapes.
function drawSim(name, x, y, w, h, col, alpha) {
  const g = ctx;
  const c = (k) => rgba(col || [1, 1, 1, 1], alpha * k);
  const p = String(name).toLowerCase();
  if (p.includes("readycheck-ready")) {
    g.strokeStyle = `rgba(80,220,90,${alpha})`; g.lineWidth = Math.max(1.5, w / 6); g.lineCap = "round";
    g.beginPath(); g.moveTo(x + w * 0.18, y + h * 0.55); g.lineTo(x + w * 0.42, y + h * 0.78); g.lineTo(x + w * 0.84, y + h * 0.24); g.stroke(); return;
  }
  if (p.includes("readycheck-notready")) {
    g.strokeStyle = `rgba(230,70,60,${alpha})`; g.lineWidth = Math.max(1.5, w / 6); g.lineCap = "round";
    g.beginPath(); g.moveTo(x + w * .25, y + h * .25); g.lineTo(x + w * .75, y + h * .75); g.moveTo(x + w * .75, y + h * .25); g.lineTo(x + w * .25, y + h * .75); g.stroke(); return;
  }
  if (p.includes("readycheck-waiting")) { g.fillStyle = `rgba(240,200,60,${alpha})`; g.font = `bold ${h}px sans-serif`; g.textAlign = "center"; g.textBaseline = "middle"; g.fillText("?", x + w / 2, y + h / 2); g.textAlign = "left"; return; }
  if (p === "sim:minimap" || p.includes("ui-minimap-background")) {
    const gr = g.createRadialGradient(x + w / 2, y + h / 2, 0, x + w / 2, y + h / 2, w / 2);
    gr.addColorStop(0, `rgba(70,96,64,${alpha})`); gr.addColorStop(1, `rgba(30,44,32,${alpha})`);
    g.fillStyle = gr; g.beginPath(); g.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, Math.PI * 2); g.fill();
    if (p === "sim:minimap") {
      g.strokeStyle = `rgba(140,170,120,${alpha * 0.3})`; g.lineWidth = 1;
      for (let i = 1; i < 5; i++) { g.beginPath(); g.moveTo(x + w * (0.2 + i * 0.12), y + h * 0.1); g.lineTo(x + w * (0.1 + i * 0.15), y + h * 0.9); g.stroke(); }
      g.fillStyle = `rgba(255,220,90,${alpha})`; g.beginPath(); g.moveTo(x + w / 2, y + h / 2 - 6); g.lineTo(x + w / 2 + 4, y + h / 2 + 5); g.lineTo(x + w / 2 - 4, y + h / 2 + 5); g.fill();
    }
    return;
  }
  if (p === "sim:minimap-border") {
    g.strokeStyle = `rgba(150,130,90,${alpha})`; g.lineWidth = 6;
    g.beginPath(); g.ellipse(x + w / 2, y + h / 2, w / 2 - 3, h / 2 - 3, 0, 0, Math.PI * 2); g.stroke(); return;
  }
  if (p.includes("minimap-trackingborder")) {
    // The ring sits in the texture's top-left 34 of 64 pixels.
    const r = w * 0.27;
    g.strokeStyle = `rgba(175,150,95,${alpha})`; g.lineWidth = Math.max(2, w * 0.06);
    g.beginPath(); g.arc(x + w * 0.285, y + h * 0.285, r - g.lineWidth / 2, 0, Math.PI * 2); g.stroke(); return;
  }
  if (p.includes("zoombutton-highlight") || p === "sim:micro-hl" || p === "sim:scroll-hl" || p === "sim:checkbox-hl") {
    const gr = g.createRadialGradient(x + w / 2, y + h / 2, 0, x + w / 2, y + h / 2, w / 2);
    gr.addColorStop(0, `rgba(255,240,200,${alpha * 0.45})`); gr.addColorStop(1, "rgba(255,240,200,0)");
    g.fillStyle = gr; g.fillRect(x, y, w, h); return;
  }
  if (p === "sim:micro-guild") {
    g.fillStyle = `rgba(40,28,20,${alpha})`; g.strokeStyle = `rgba(200,160,80,${alpha})`; g.lineWidth = 1.5;
    g.beginPath(); g.roundRect(x + 1, y + 1, w - 2, h - 2, 4); g.fill(); g.stroke();
    g.fillStyle = `rgba(60,110,200,${alpha})`; g.beginPath(); g.moveTo(x + w * .25, y + h * .2); g.lineTo(x + w * .75, y + h * .2); g.lineTo(x + w * .75, y + h * .6); g.lineTo(x + w * .5, y + h * .8); g.lineTo(x + w * .25, y + h * .6); g.fill();
    return;
  }
  if (p === "sim:track") { g.fillStyle = `rgba(0,0,0,${alpha * 0.35})`; g.fillRect(x + w * 0.3, y, w * 0.4, h); return; }
  if (p === "sim:thumb") { g.fillStyle = `rgba(150,140,120,${alpha})`; g.beginPath(); g.roundRect(x + w * 0.2, y + 2, w * 0.6, h - 4, 3); g.fill(); return; }
  if (p.startsWith("sim:scroll-up") || p.startsWith("sim:scroll-down")) {
    const dis = p.endsWith("disabled");
    g.fillStyle = dis ? `rgba(90,90,90,${alpha})` : `rgba(190,170,120,${alpha})`;
    const up = p.startsWith("sim:scroll-up");
    g.beginPath();
    if (up) { g.moveTo(x + w / 2, y + h * .3); g.lineTo(x + w * .78, y + h * .7); g.lineTo(x + w * .22, y + h * .7); }
    else { g.moveTo(x + w / 2, y + h * .7); g.lineTo(x + w * .78, y + h * .3); g.lineTo(x + w * .22, y + h * .3); }
    g.fill(); return;
  }
  if (p === "sim:checkbox") {
    g.fillStyle = `rgba(10,10,14,${alpha * 0.85})`; g.strokeStyle = `rgba(170,150,110,${alpha})`; g.lineWidth = 1.5;
    g.beginPath(); g.roundRect(x + w * .18, y + h * .18, w * .64, h * .64, 2); g.fill(); g.stroke(); return;
  }
  if (p === "sim:check" || p === "sim:check-disabled") {
    g.strokeStyle = p === "sim:check" ? `rgba(255,210,60,${alpha})` : `rgba(140,140,140,${alpha})`; g.lineWidth = Math.max(2, w / 9); g.lineCap = "round";
    g.beginPath(); g.moveTo(x + w * .3, y + h * .52); g.lineTo(x + w * .45, y + h * .68); g.lineTo(x + w * .72, y + h * .3); g.stroke(); return;
  }
  if (p.startsWith("atlas:")) { g.fillStyle = `rgba(200,200,200,${alpha * 0.25})`; g.fillRect(x, y, w, h); return; }
  // unknown Blizzard art: a faint marker so it's visible something is meant to be there
  g.fillStyle = `rgba(255,0,255,${alpha * 0.18})`; g.fillRect(x, y, w, h);
}

function isWhite(path) { return typeof path === "string" && /white8x8|ui-tooltip-background|white$/i.test(path); }

function setClip(clip) {
  if (!clip) return;
  ctx.beginPath(); ctx.rect(clip[0], clip[1], clip[2], clip[3]); ctx.clip();
}

function drawTex(op) {
  const [x, y, w, h] = op.r;
  if (w <= 0 || h <= 0) return;
  const vc = op.vc;
  const tl = vc ? vc[0] : [1, 1, 1, 1], tr = vc ? vc[1] : tl, bl = vc ? vc[2] : tl, br = vc ? vc[3] : tl;
  ctx.save();
  setClip(op.clip);
  if (op.add) ctx.globalCompositeOperation = "lighter";
  if (op.rot) { ctx.translate(x + w / 2, y + h / 2); ctx.rotate(-op.rot); ctx.translate(-(x + w / 2), -(y + h / 2)); }
  if (op.mask && /portraitalphamask|circle/i.test(op.mask)) { ctx.beginPath(); ctx.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, Math.PI * 2); ctx.clip(); }
  const mult = (c, d) => [c[0] * d[0], c[1] * d[1], c[2] * d[2], (c[3] === undefined ? 1 : c[3]) * (d[3] === undefined ? 1 : d[3])];
  if (op.fill || isWhite(op.path)) {
    const base = op.fill || [1, 1, 1, 1];
    const eq = (a, b) => a.every((v, i) => Math.abs(v - b[i]) < 1e-3);
    if (eq(tl, tr) && eq(bl, br) && !eq(tl, bl)) {
      const gr = ctx.createLinearGradient(0, y, 0, y + h);
      gr.addColorStop(0, rgba(mult(base, tl), op.a)); gr.addColorStop(1, rgba(mult(base, bl), op.a));
      ctx.fillStyle = gr;
    } else if (eq(tl, bl) && eq(tr, br) && !eq(tl, tr)) {
      const gr = ctx.createLinearGradient(x, 0, x + w, 0);
      gr.addColorStop(0, rgba(mult(base, tl), op.a)); gr.addColorStop(1, rgba(mult(base, tr), op.a));
      ctx.fillStyle = gr;
    } else ctx.fillStyle = rgba(mult(base, tl), op.a);
    ctx.fillRect(x, y, w, h);
    ctx.restore();
    return;
  }
  let path = op.path, tc = op.tc || [0, 1, 0, 1];
  if (/ICONS-CLASSES/i.test(path)) {
    const cls = classFromCoords(tc[0], tc[1], tc[2], tc[3]);
    path = "Interface\\Icons\\classicon_" + cls; tc = [0.08, 0.92, 0.08, 0.92];
  }
  const url = textureURL(path);
  if (!url) { drawSim(path, x, y, w, h, tl, op.a * (tl[3] === undefined ? 1 : tl[3])); ctx.restore(); return; }
  const img = getImage(url);
  if (!img) { ctx.restore(); return; }
  if (op.desat) ctx.filter = "grayscale(1)";
  const avg = [(tl[0] + tr[0] + bl[0] + br[0]) / 4, (tl[1] + tr[1] + bl[1] + br[1]) / 4, (tl[2] + tr[2] + bl[2] + br[2]) / 4, (tl[3] + tr[3] + bl[3] + br[3]) / 4];
  ctx.globalAlpha = op.a * avg[3];
  const src = tinted(img, avg);
  const iw = img.width, ih = img.height;
  let [l, r, t, b] = tc;
  const flipX = l > r, flipY = t > b;
  if (flipX) [l, r] = [r, l];
  if (flipY) [t, b] = [b, t];
  ctx.translate(x + (flipX ? w : 0), y + (flipY ? h : 0));
  ctx.scale(flipX ? -1 : 1, flipY ? -1 : 1);
  ctx.drawImage(src, l * iw, t * ih, Math.max(0.01, (r - l) * iw), Math.max(0.01, (b - t) * ih), 0, 0, w, h);
  ctx.restore();
}

// Inline |T textures inside text.
function drawInlineIcon(seg, x, y, size, alpha) {
  let path = seg.path, tex = seg.tex || [];
  let tc = [0, 1, 0, 1];
  if (tex.length >= 6 && tex[0] > 0 && tex[1] > 0) tc = [tex[2] / tex[0], tex[3] / tex[0], tex[4] / tex[1], tex[5] / tex[1]];
  if (/ICONS-CLASSES/i.test(path)) { path = "Interface\\Icons\\classicon_" + classFromCoords(...tc); tc = [0.08, 0.92, 0.08, 0.92]; }
  const yy = y + (size - seg.h) / 2;
  const url = textureURL(path);
  if (!url) { drawSim(path, x, yy, seg.w, seg.h, [1, 1, 1, 1], alpha); return; }
  const img = getImage(url);
  if (!img) return;
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.drawImage(img, tc[0] * img.width, tc[2] * img.height, (tc[1] - tc[0]) * img.width, (tc[3] - tc[2]) * img.height, x, yy, seg.w, seg.h);
  ctx.restore();
}

let linkBoxes = [];
// Draws laid-out lines at (x, y) in UI units (the caller has scaled the context).
function drawLines(L, x, y, boxW, jh, size, spacing, base, alpha, shadow, so, flags, truncateW, linkOwner, s, origin) {
  const outline = /OUTLINE/.test(flags || "");
  ctx.font = L.font;
  ctx.textBaseline = "middle";
  L.lines.forEach((line, li) => {
    let lx = x;
    const lw = Math.min(line.w, truncateW > 0 ? truncateW : line.w);
    if (jh === "CENTER") lx = x + (boxW - lw) / 2;
    else if (jh === "RIGHT") lx = x + boxW - lw;
    const ly = y + li * (size + spacing);
    let segs = line.segs;
    let ell = false;
    if (truncateW > 0 && line.w > truncateW + 0.5) {
      // cut to fit with an ellipsis
      const ellW = textWidth(L.font, "...");
      const out = [];
      let used = 0;
      for (const sg of segs) {
        if (used + sg.w <= truncateW - ellW) { out.push(sg); used += sg.w; continue; }
        if (sg.k === "t") {
          let n = sg.s.length;
          while (n > 0 && used + textWidth(L.font, sg.s.slice(0, n)) > truncateW - ellW) n--;
          if (n > 0) out.push({ ...sg, s: sg.s.slice(0, n), w: textWidth(L.font, sg.s.slice(0, n)) });
        }
        break;
      }
      segs = out; ell = true;
      lx = jh === "CENTER" ? x + (boxW - truncateW) / 2 : jh === "RIGHT" ? x + boxW - truncateW : x;
    }
    let cx = lx;
    let lastColor = base;
    const all = ell ? [...segs, { k: "t", s: "...", w: textWidth(L.font, "..."), c: segs.length ? segs[segs.length - 1].c : null }] : segs;
    for (const sg of all) {
      if (sg.k === "i") { drawInlineIcon(sg, cx, ly, size, alpha); cx += sg.w; continue; }
      const col = sg.c ? [sg.c[0], sg.c[1], sg.c[2], base[3]] : base;
      lastColor = col;
      if (shadow) { ctx.fillStyle = rgba(shadow, alpha); ctx.fillText(sg.s, cx + so[0], ly + size / 2 - so[1]); }
      if (outline) { ctx.strokeStyle = `rgba(0,0,0,${alpha})`; ctx.lineWidth = /THICK/.test(flags) ? 3 : 2; ctx.strokeText(sg.s, cx, ly + size / 2); }
      ctx.fillStyle = rgba(col, alpha);
      ctx.fillText(sg.s, cx, ly + size / 2);
      if (sg.link && linkOwner) {
        linkBoxes.push({ id: linkOwner, link: sg.link, text: sg.s, x: origin[0] + cx * s, y: origin[1] + ly * s, w: sg.w * s, h: size * s });
      }
      cx += sg.w;
    }
  });
}

function drawText(op) {
  const [x, y, w, h] = op.r;
  const s = op.s || 1;
  const boxW = w / s, boxH = h / s;
  const L = layout(op.text, op.font, op.size, op.wrap ? boxW : -1, !!op.wrap, !!op.nsw, op.sp || 0, op.ml || 0, false);
  ctx.save();
  setClip(op.clip);
  ctx.translate(x, y);
  ctx.scale(s, s);
  let ty = 0;
  if (op.jv === "MIDDLE") ty = (boxH - L.h) / 2;
  else if (op.jv === "BOTTOM") ty = boxH - L.h;
  const truncateW = !op.wrap && L.w > boxW + 0.5 ? boxW : 0;
  if (op.wrap && L.h > boxH + 1 && boxH > 0) {
    // more lines than the box holds: WoW drops the rest
    const fit = Math.max(1, Math.floor((boxH + (op.sp || 0)) / (op.size + (op.sp || 0))));
    if (fit < L.lines.length) { L.lines = L.lines.slice(0, fit); ty = op.jv === "MIDDLE" ? (boxH - (fit * op.size)) / 2 : op.jv === "BOTTOM" ? boxH - fit * op.size : 0; }
  }
  drawLines(L, 0, ty, boxW, op.jh, op.size, op.sp || 0, op.color, op.a, op.shadow, op.so || [0, 0], op.flags, truncateW, null, s, [x, y]);
  ctx.restore();
}

function drawSMF(op) {
  const [x, y, w, h] = op.r;
  const s = op.s || 1;
  const boxW = w / s, boxH = h / s;
  ctx.save();
  setClip(op.clip);
  ctx.beginPath(); ctx.rect(x, y, w, h); ctx.clip();
  ctx.translate(x, y);
  ctx.scale(s, s);
  let bottom = boxH;
  const sp = op.sp || 0;
  for (let i = op.lines.length - 1 - (op.off || 0); i >= 0 && bottom > 0; i--) {
    const ln = op.lines[i];
    const L = layout(ln.x, op.font, op.size, boxW, true, true, sp, 0, !!op.indent);
    const top = bottom - L.h;
    const base = [ln.c[0], ln.c[1], ln.c[2], 1];
    drawLines(L, 0, top, boxW, op.jh === "CENTER" ? "CENTER" : op.jh === "RIGHT" ? "RIGHT" : "LEFT", op.size, sp, base, op.a, op.shadow, op.so || [0, 0], op.flags, 0, op.links ? op.id : null, s, [x, y]);
    bottom = top - sp;
  }
  ctx.restore();
}

// ---------- tooltip ----------

function drawTooltip(tip) {
  if (!tip) return;
  const pad = 10, fileH = "Fonts\\FRIZQT__.TTF";
  const wrapAt = 280;
  let width = Math.max(tip.minW || 0, 40);
  const prepared = tip.lines.map((l, i) => {
    const size = i === 0 ? 14 : 12;
    const left = layout(l.l, fileH, size, -1, false, false, 2, 0, false);
    const right = l.r !== undefined ? layout(l.r, fileH, size, -1, false, false, 2, 0, false) : null;
    const need = left.w + (right ? right.w + 20 : 0);
    if (!l.wrap || need < wrapAt) width = Math.max(width, Math.min(need, l.wrap ? wrapAt : 9999));
    return { l, size, left, right };
  });
  for (const p of prepared) if (p.l.wrap && p.left.w > width) { p.left = layout(p.l.l, fileH, p.size, Math.max(width, wrapAt), true, false, 2, 0, false); width = Math.max(width, Math.min(p.left.w, wrapAt)); }
  let height = 0;
  prepared.forEach((p, i) => { height += p.left.h + (i ? 2 : 0); });
  const W = width + pad * 2, H = height + pad * 2;
  let x, y;
  const o = tip.owner;
  const ax = tip.ax || 0, ay = tip.ay || 0;
  const a = tip.anchor || "ANCHOR_LEFT";
  if (!o || a === "ANCHOR_CURSOR") { x = tip.mouse[0] + 12; y = tip.mouse[1] - H - 4; }
  else if (a === "ANCHOR_RIGHT") { x = o[0] + o[2] + ax; y = o[1] - H - ay; }
  else if (a === "ANCHOR_LEFT") { x = o[0] - W + ax; y = o[1] - H - ay; }
  else if (a === "ANCHOR_TOP") { x = o[0] + o[2] / 2 - W / 2 + ax; y = o[1] - H - ay; }
  else if (a === "ANCHOR_BOTTOM") { x = o[0] + o[2] / 2 - W / 2 + ax; y = o[1] + o[3] - ay; }
  else if (a === "ANCHOR_TOPLEFT") { x = o[0] + ax; y = o[1] - H - ay; }
  else if (a === "ANCHOR_TOPRIGHT") { x = o[0] + o[2] - W + ax; y = o[1] - H - ay; }
  else if (a === "ANCHOR_BOTTOMLEFT") { x = o[0] - W + ax; y = o[1] + o[3] - ay; }
  else if (a === "ANCHOR_BOTTOMRIGHT") { x = o[0] + o[2] + ax; y = o[1] + o[3] - ay; }
  else { x = screenW - W - 80; y = screenH - H - 120; }
  x = Math.max(0, Math.min(x, screenW - W)); y = Math.max(0, Math.min(y, screenH - H));
  ctx.save();
  ctx.fillStyle = "rgba(4,6,14,0.92)";
  ctx.strokeStyle = "rgba(150,150,160,0.9)"; ctx.lineWidth = 1.5;
  ctx.beginPath(); ctx.roundRect(x, y, W, H, 4); ctx.fill(); ctx.stroke();
  let cy = y + pad;
  prepared.forEach((p, i) => {
    if (i) cy += 2;
    drawLines(p.left, x + pad, cy, width, "LEFT", p.size, 2, [...p.l.lc.slice(0, 3), 1], 1, [0, 0, 0, 1], [1, -1], "", 0, null, 1, [0, 0]);
    if (p.right) drawLines(p.right, x + pad, cy, width, "RIGHT", p.size, 2, [...p.l.rc.slice(0, 3), 1], 1, [0, 0, 0, 1], [1, -1], "", 0, null, 1, [0, 0]);
    cy += p.left.h;
  });
  ctx.restore();
}

// ---------- the scene ----------

function drawBackground() {
  const g = ctx.createLinearGradient(0, 0, 0, screenH);
  g.addColorStop(0, "#26313b"); g.addColorStop(0.55, "#1b2229"); g.addColorStop(1, "#121519");
  ctx.fillStyle = g; ctx.fillRect(0, 0, screenW, screenH);
  // a faint city skyline, so the window reads as floating over the game
  ctx.fillStyle = "rgba(255,255,255,0.025)";
  const base = screenH * 0.72;
  for (let i = 0; i < 26; i++) {
    const bx = (i * 97) % screenW, bw = 40 + (i * 37) % 70, bh = 60 + (i * 53) % 160;
    ctx.fillRect(bx, base - bh, bw, bh);
    if (i % 4 === 0) { ctx.beginPath(); ctx.moveTo(bx, base - bh); ctx.lineTo(bx + bw / 2, base - bh - 40); ctx.lineTo(bx + bw, base - bh); ctx.fill(); }
  }
  ctx.fillStyle = "rgba(0,0,0,0.25)"; ctx.fillRect(0, base, screenW, screenH - base);
}

function draw() {
  if (!frame) return;
  const dpr = window.devicePixelRatio || 1;
  ctx.setTransform(dpr * zoom, 0, 0, dpr * zoom, 0, 0);
  ctx.globalAlpha = 1; ctx.globalCompositeOperation = "source-over"; ctx.filter = "none";
  drawBackground();
  linkBoxes = [];
  for (const op of frame.ops) {
    try {
      if (op.t === "tex") drawTex(op);
      else if (op.t === "text") drawText(op);
      else if (op.t === "smf") drawSMF(op);
    } catch (e) { console.warn("draw", op, e); }
  }
  drawTooltip(frame.tip);
  if (inspectOn && frame.hover) {
    ctx.font = "12px monospace"; ctx.fillStyle = "rgba(0,0,0,.7)";
    const t = frame.hover; const w = ctx.measureText(t).width + 12;
    ctx.fillRect(4, screenH - 22, w, 18); ctx.fillStyle = "#9fe"; ctx.textBaseline = "middle"; ctx.fillText(t, 10, screenH - 13);
  }
}

// ---------- applying a frame from the engine ----------

function apply(json) {
  if (!json) return;
  let f;
  try { f = JSON.parse(json); } catch (e) { console.error("bad frame", e, json.slice(0, 400)); return; }
  frame = f;
  canvas.style.cursor = f.cursor === "pointer" ? "pointer" : f.cursor === "text" ? "text" : f.cursor === "move" ? "move" : "default";
  if (f.logs && f.logs.length) for (const l of f.logs) addLog(l.k, l.x);
  if (f.errors) showErrors(f.errors);
  if (f.state) showState(f.state);
  syncFocus(f.focus);
  syncMenu(f.menu);
  draw();
}

function call(name, ...args) {
  const fn = F[name];
  if (!fn) return;
  let res;
  try { res = fn(...args); } catch (e) { addLog("error", "engine: " + (e && e.message ? e.message : e)); console.error(e); return; }
  apply(res);
}

// ---------- edit box overlay ----------

let editEl = null, editState = null;
function keyName(e) {
  const map = { Escape: "ESCAPE", Enter: "ENTER", Tab: "TAB", " ": "SPACE", ArrowUp: "UP", ArrowDown: "DOWN", ArrowLeft: "LEFT", ArrowRight: "RIGHT",
    Backspace: "BACKSPACE", Delete: "DELETE", Home: "HOME", End: "END", PageUp: "PAGEUP", PageDown: "PAGEDOWN", Shift: "LSHIFT", Control: "LCTRL", Alt: "LALT" };
  if (map[e.key]) return map[e.key];
  if (/^F\d+$/.test(e.key)) return e.key;
  if (e.key.length === 1) return e.key.toUpperCase();
  return e.key.toUpperCase();
}
function syncFocus(fo) {
  const layer = $("#overlay");
  if (!fo) {
    if (editEl) { editEl.remove(); editEl = null; editState = null; canvas.focus({ preventScroll: true }); }
    return;
  }
  const multi = fo.multi === 1;
  if (!editEl || editState.id !== fo.id || (editEl.tagName === "TEXTAREA") !== multi) {
    if (editEl) editEl.remove();
    editEl = document.createElement(multi ? "textarea" : "input");
    editEl.className = "wow-edit";
    editEl.spellcheck = false;
    editEl.autocomplete = "off";
    layer.appendChild(editEl);
    editState = { id: fo.id, tv: -1, sv: -1, cv: -1 };
    editEl.addEventListener("input", () => call("editText", editEl.value, editEl.selectionEnd));
    editEl.addEventListener("keydown", (e) => {
      const k = keyName(e);
      if (k === "ENTER" && multi && e.shiftKey) { /* let the addon decide via OnEnterPressed */ }
      if (k === "ENTER" || k === "ESCAPE" || k === "TAB") e.preventDefault();
      if ((k === "UP" || k === "DOWN") && !multi) e.preventDefault();
      call("editKey", "down", k, e.shiftKey, e.ctrlKey, e.altKey);
    });
    editEl.addEventListener("keyup", (e) => { call("editKey", "up", keyName(e), e.shiftKey, e.ctrlKey, e.altKey); });
    editEl.addEventListener("select", () => F.editCursor && F.editCursor(editEl.selectionEnd));
    editEl.addEventListener("click", () => F.editCursor && F.editCursor(editEl.selectionEnd));
    editEl.addEventListener("wheel", (e) => { if (!multi) { e.preventDefault(); } }, { passive: false });
  }
  const s = fo.s || 1;
  let [x, y, w, h] = fo.r;
  if (multi && fo.clip) {
    const c = fo.clip;
    const nx = Math.max(x, c[0]), ny = Math.max(y, c[1]);
    w = Math.min(x + w, c[0] + c[2]) - nx; h = Math.min(y + h, c[1] + c[3]) - ny; x = nx; y = ny;
  }
  const st = editEl.style;
  st.left = x * zoom + "px"; st.top = y * zoom + "px"; st.width = Math.max(4, w) * zoom + "px"; st.height = Math.max(4, h) * zoom + "px";
  st.font = cssFont(fo.font, fo.size * s * zoom);
  st.color = rgba(fo.color);
  st.paddingLeft = fo.ins[0] * s * zoom + "px"; st.paddingRight = fo.ins[1] * s * zoom + "px";
  st.paddingTop = (multi ? fo.ins[2] : 0) * s * zoom + "px"; st.paddingBottom = (multi ? fo.ins[3] : 0) * s * zoom + "px";
  st.textAlign = fo.jh === "CENTER" ? "center" : fo.jh === "RIGHT" ? "right" : "left";
  editEl.maxLength = fo.max > 0 ? fo.max : 100000;
  editEl.inputMode = fo.numeric ? "numeric" : "text";
  if (editState.tv !== fo.tv) { editState.tv = fo.tv; if (editEl.value !== fo.text) editEl.value = fo.text; }
  if (document.activeElement !== editEl) editEl.focus({ preventScroll: true });
  if (editState.sv !== fo.sv && fo.sel) { editState.sv = fo.sv; try { editEl.setSelectionRange(fo.sel[0], fo.sel[1]); } catch { /* ignore */ } }
  if (editState.cv !== fo.cv) { editState.cv = fo.cv; try { editEl.setSelectionRange(fo.cursor, fo.cursor); } catch { /* ignore */ } }
}

// ---------- context menu ----------

function syncMenu(menu) {
  const host = $("#menu");
  host.innerHTML = "";
  if (!menu) { host.hidden = true; return; }
  host.hidden = false;
  const build = (items) => {
    const ul = document.createElement("ul");
    for (const it of items) {
      const li = document.createElement("li");
      if (it.k === "divider") { li.className = "div"; ul.appendChild(li); continue; }
      li.innerHTML = wowHTML(it.x);
      if (it.k === "title") li.className = "title";
      else {
        li.className = "item" + (it.en ? "" : " disabled");
        if (it.k === "checkbox" || it.k === "radio") li.classList.add(it.sel === 1 ? "on" : "off", it.k);
        if (it.sub) { li.classList.add("has-sub"); li.appendChild(build(it.sub)); }
        else if (it.en) li.addEventListener("mousedown", (e) => { e.stopPropagation(); e.preventDefault(); call("menu", it.id); });
      }
      ul.appendChild(li);
    }
    return ul;
  };
  host.appendChild(build(menu.items));
  host.style.left = menu.x * zoom + "px";
  host.style.top = menu.y * zoom + "px";
  requestAnimationFrame(() => {
    const r = host.getBoundingClientRect(), pr = host.parentElement.getBoundingClientRect();
    if (r.right > pr.right) host.style.left = Math.max(0, menu.x * zoom - r.width) + "px";
    if (r.bottom > pr.bottom) host.style.top = Math.max(0, menu.y * zoom - r.height) + "px";
  });
}

// ---------- WoW markup to HTML (log, menus) ----------

function esc(s) { return s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]); }
function wowHTML(text) {
  let out = "", depth = 0;
  for (const t of parseMarkup(String(text))) {
    if (t.k === "n") { out += "<br>"; continue; }
    if (t.k === "i") { out += "◆"; continue; }
    const s = esc(t.s);
    out += t.c ? `<span style="color:rgb(${t.c.map((v) => Math.round(v * 255)).join(",")})">${s}</span>` : s;
  }
  void depth;
  return out;
}

// ---------- side panel ----------

let inspectOn = false;
function addLog(kind, text) {
  const target = kind === "addon" ? $("#log-addon") : kind === "missing" ? $("#log-missing") : $("#log-chat");
  const div = document.createElement("div");
  div.className = "log " + kind;
  const label = { secure: "secure ", blocked: "blocked ", game: "game ", filtered: "hidden ", error: "error ", missing: "" }[kind] || "";
  div.innerHTML = (label ? `<b>${label}</b>` : "") + wowHTML(text);
  target.appendChild(div);
  while (target.childElementCount > 600) target.firstElementChild.remove();
  target.scrollTop = target.scrollHeight;
  if (kind === "missing") $("#missing-count").textContent = String($("#log-missing").childElementCount);
}
function showErrors(errs) {
  const box = $("#errors");
  box.innerHTML = "";
  $("#error-count").textContent = errs.length ? String(errs.length) : "";
  $("#error-count").hidden = errs.length === 0;
  for (const e of errs) {
    const d = document.createElement("details");
    d.innerHTML = `<summary>${e.n > 1 ? `<span class="n">×${e.n}</span> ` : ""}${esc(e.msg)}</summary><pre>${esc(e.trace)}</pre>`;
    box.appendChild(d);
  }
  if (errs.length) $("#tab-errors").classList.add("alert");
}
let lastState = null;
function showState(st) {
  lastState = st;
  $("#role").value = st.role;
  $("#combat").checked = st.combat;
  $("#instance").value = st.instance || "";
  $("#clock").textContent = new Date(st.server * 1000).toLocaleString([], { weekday: "short", hour: "2-digit", minute: "2-digit" });
  $("#version").textContent = st.version ? "v" + st.version : "";
  $("#player").textContent = st.player;
  const names = $("#say-name");
  if (names.dataset.n !== String(st.roster.length)) {
    names.dataset.n = String(st.roster.length);
    const cur = names.value;
    names.innerHTML = st.roster.slice(1).map((n) => `<option>${esc(n)}</option>`).join("");
    if (cur) names.value = cur;
  }
  const opts = $("#options");
  const sig = JSON.stringify(st.settings.map((s) => [s.name, s.kind]));
  if (opts.dataset.sig !== sig) {
    opts.dataset.sig = sig;
    opts.innerHTML = st.settings.length ? "" : '<p class="muted">The addon registered no options.</p>';
    for (const s of st.settings) {
      const row = document.createElement("label");
      row.className = "opt";
      row.title = s.tip || "";
      if (s.kind === "checkbox" || s.kind === "boolean") {
        row.innerHTML = `<input type="checkbox" data-i="${s.i}"> <span>${esc(s.name)}</span>`;
        row.querySelector("input").addEventListener("change", (e) => call("control", "setting", s.i, e.target.checked));
      } else if (s.kind === "slider") {
        row.innerHTML = `<span>${esc(s.name)}</span><input type="range" data-i="${s.i}" min="${s.lo}" max="${s.hi}" step="${s.step}"><output></output>`;
        row.querySelector("input").addEventListener("input", (e) => call("control", "setting", s.i, parseFloat(e.target.value)));
      }
      opts.appendChild(row);
    }
  }
  for (const s of st.settings) {
    const el = opts.querySelector(`[data-i="${s.i}"]`);
    if (!el) continue;
    if (el.type === "checkbox") el.checked = s.v === true;
    else if (document.activeElement !== el) { el.value = s.v; el.nextElementSibling.textContent = s.label; }
    else el.nextElementSibling.textContent = s.label;
  }
  if (st.reload && !booting) reloadUI();
}

// ---------- boot / reload ----------

async function fetchText(url) { const r = await fetch(url, { cache: "no-store" }); return r.ok ? r.text() : ""; }

async function boot() {
  booting = true;
  $("#loading").hidden = false;
  try {
    if (!factory) factory = new wasmoon.LuaFactory("/sim/vendor/glue.wasm");
    if (lua) { try { lua.global.close(); } catch { /* ignore */ } lua = null; }
    lua = await factory.createEngine({ injectObjects: false, enableProxy: false, openStandardLibs: true });
    lua.global.set("JS_measure", jsMeasure);
    lua.global.set("JS_log", (kind, text) => { if (kind === "error") console.warn("[lua]", text); });
    for (const f of ["engine.lua", "render.lua", "world.lua", "seed.lua", "boot.lua"]) {
      const src = await fetchText("/sim/" + f);
      await factory.mountFile("/sim/" + f, src);
      await lua.doFile("/sim/" + f);
    }
    const index = JSON.parse(await fetchText("/addon-index") || "[]");
    await loadFonts(index);
    const toc = await fetchText("/addon/Perpetua.toc");
    const names = toc.split(/\r?\n/).filter((l) => /\.lua\s*$/.test(l) && !l.startsWith("#")).map((l) => l.trim());
    const add = lua.global.get("SIM_addFile");
    let siteData = await fetchText("/seed/sitedata");
    for (const n of names) {
      let src = await fetchText("/addon/" + n);
      if (n === "SiteData.lua" && siteData.trim()) src = siteData;
      add(n, src);
    }
    let saved = store.get("perpetua-sim-sv") || "", charSaved = store.get("perpetua-sim-char") || "";
    if (!saved) saved = await fetchText("/seed/account");
    // ?dark=0 / ?dark=1 boots in the navy or the dark look, whatever the SavedVariables say (screenshots of both).
    const darkQ = new URLSearchParams(location.search).get("dark");
    if (darkQ !== null) {
      saved = saved.replace(/\["dark"\]\s*=\s*\w+,?\s*/g, "");
      if (darkQ === "1") saved = saved.replace(/PerpetuaDB\s*=\s*\{/, 'PerpetuaDB = { ["dark"] = true, ');
    }
    // ?set=key=value (repeatable) sets a string setting in PerpetuaDB before boot, e.g. ?set=buttonStyle=quiet.
    for (const kv of new URLSearchParams(location.search).getAll("set")) {
      const m = kv.match(/^(\w+)=([\w.-]*)$/);
      if (!m) continue;
      saved = saved.replace(new RegExp('\\["' + m[1] + '"\\]\\s*=\\s*[^,\\n]+,?\\s*', "g"), "");
      saved = saved.replace(/PerpetuaDB\s*=\s*\{/, 'PerpetuaDB = { ["' + m[1] + '"] = "' + m[2] + '", ');
    }
    for (const k of ["mouse", "hyperlink", "key", "editText", "editCursor", "editKey", "menu", "tick", "resize", "render", "control", "fastForward", "saveVariables", "boot"]) {
      F[k] = lua.global.get("SIM_" + k);
    }
    resize(true);
    call("boot", toc, saved, charSaved, screenW, screenH);
    call("fastForward", 12);
    call("control", "compartment");
    // ?tab=Calendar opens a page; ?run=<lua> runs code after login (both handy for links and screenshots).
    const q = new URLSearchParams(location.search);
    if (q.get("tab")) call("control", "lua", `SIM.ns.showTab(${JSON.stringify(q.get("tab"))})`);
    if (q.get("run")) call("control", "lua", q.get("run"));
  } catch (e) {
    addLog("error", "boot failed: " + (e && e.message ? e.message : e));
    console.error(e);
  }
  booting = false;
  $("#loading").hidden = true;
}

function saveVariables() {
  if (!F.saveVariables) return;
  try {
    store.set("perpetua-sim-sv", F.saveVariables("account"));
    store.set("perpetua-sim-char", F.saveVariables("char"));
  } catch (e) { addLog("error", "couldn't save variables: " + e.message); }
}
async function reloadUI() {
  if (booting) return;
  saveVariables();
  addLog("game", "──────── /reload ────────");
  frame = null;
  await boot();
}
async function resetData() {
  store.del("perpetua-sim-sv"); store.del("perpetua-sim-char");
  addLog("game", "──────── fresh SavedVariables ────────");
  frame = null;
  await boot();
}

// ---------- input ----------

function pos(e) {
  const r = canvas.getBoundingClientRect();
  return [(e.clientX - r.left) / zoom, (e.clientY - r.top) / zoom];
}
const BTN = ["LeftButton", "MiddleButton", "RightButton", "Button4", "Button5"];
let pendingMove = null, lastLink = null;
canvas.addEventListener("mousemove", (e) => { pendingMove = [pos(e), e.shiftKey, e.ctrlKey, e.altKey]; });
canvas.addEventListener("mousedown", (e) => {
  e.preventDefault();
  if (!editEl) canvas.focus({ preventScroll: true });
  flushMove();
  const [x, y] = pos(e);
  call("mouse", "down", x, y, BTN[e.button] || "LeftButton", e.shiftKey, e.ctrlKey, e.altKey, 0);
});
window.addEventListener("mouseup", (e) => {
  if (!F.mouse) return;
  flushMove();
  const [x, y] = pos(e);
  call("mouse", "up", x, y, BTN[e.button] || "LeftButton", e.shiftKey, e.ctrlKey, e.altKey, 0);
});
canvas.addEventListener("wheel", (e) => {
  e.preventDefault();
  const [x, y] = pos(e);
  call("mouse", "wheel", x, y, "LeftButton", e.shiftKey, e.ctrlKey, e.altKey, e.deltaY < 0 ? 1 : -1);
}, { passive: false });
canvas.addEventListener("contextmenu", (e) => e.preventDefault());
canvas.addEventListener("mouseleave", () => { pendingMove = null; call("mouse", "leave", 0, 0, "LeftButton", false, false, false, 0); });
function flushMove() {
  if (!pendingMove || !F.mouse) return;
  const [[x, y], sh, ct, al] = pendingMove;
  pendingMove = null;
  call("mouse", "move", x, y, "LeftButton", sh, ct, al, 0);
  const hit = linkBoxes.find((b) => x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h);
  const key = hit ? hit.id + "|" + hit.link : null;
  if (key !== lastLink) { lastLink = key; call("hyperlink", hit ? hit.id : 0, hit ? hit.link : "", hit ? hit.text : ""); }
}
canvas.addEventListener("keydown", (e) => {
  if (!F.key) return;
  if (e.key === "F5" || (e.ctrlKey && (e.key === "r" || e.key === "R"))) return; // the browser's reload
  e.preventDefault();
  call("key", "down", keyName(e), e.shiftKey, e.ctrlKey, e.altKey);
});
canvas.addEventListener("keyup", (e) => { if (F.key) call("key", "up", keyName(e), e.shiftKey, e.ctrlKey, e.altKey); });

function resize(silent) {
  const host = $("#game");
  const r = host.getBoundingClientRect();
  const dpr = window.devicePixelRatio || 1;
  canvas.width = Math.floor(r.width * dpr); canvas.height = Math.floor(r.height * dpr);
  canvas.style.width = r.width + "px"; canvas.style.height = r.height + "px";
  screenW = r.width / zoom; screenH = r.height / zoom;
  if (!silent && F.resize) call("resize", screenW, screenH);
}
window.addEventListener("resize", () => resize(false));

// ---------- time ----------

let lastT = performance.now(), acc = 0;
function loop(t) {
  const dt = Math.min(0.25, (t - lastT) / 1000);
  lastT = t;
  flushMove();
  acc += dt;
  if (F.tick && !booting && acc >= 1 / 30) { call("tick", acc * speed); acc = 0; }
  if (redrawSoon) { redrawSoon = false; draw(); }
  requestAnimationFrame(loop);
}

// ---------- controls ----------

$("#role").addEventListener("change", (e) => call("control", "role", e.target.value));
$("#combat").addEventListener("change", (e) => call("control", "combat", e.target.checked));
$("#instance").addEventListener("change", (e) => call("control", "instance", e.target.value));
$("#reload").addEventListener("click", () => reloadUI());
$("#reset").addEventListener("click", () => { if (confirmReset()) resetData(); });
function confirmReset() { return window.confirm("Throw away the sim's SavedVariables and start from the made-up guild again?"); }
$("#skip").addEventListener("click", () => call("control", "advance", 60));
$("#speed").addEventListener("change", (e) => { speed = parseFloat(e.target.value) || 1; });
$("#zoom").value = String(zoom);
$("#zoom").addEventListener("change", (e) => { zoom = parseFloat(e.target.value) || 1; store.set("perpetua-sim-zoom", String(zoom)); resize(false); });
$("#inspect").addEventListener("change", (e) => { inspectOn = e.target.checked; draw(); });
$("#chatline").addEventListener("keydown", (e) => {
  if (e.key !== "Enter") return;
  const v = e.target.value.trim();
  if (!v) return;
  e.target.value = "";
  call("control", "slash", v);
});
$("#say").addEventListener("submit", (e) => {
  e.preventDefault();
  const text = $("#say-text").value.trim();
  if (!text) return;
  $("#say-text").value = "";
  call("control", "say", $("#say-name").value, text, $("#say-officer").checked);
});
document.querySelectorAll("[data-scenario]").forEach((b) => b.addEventListener("click", () => call("control", "scenario", b.dataset.scenario, b.dataset.arg || "")));
document.querySelectorAll("[data-slash]").forEach((b) => b.addEventListener("click", () => call("control", "slash", b.dataset.slash)));
$("#compartment").addEventListener("click", () => call("control", "compartment"));
document.querySelectorAll(".tabs button").forEach((b) => b.addEventListener("click", () => {
  document.querySelectorAll(".tabs button").forEach((x) => x.classList.toggle("on", x === b));
  document.querySelectorAll(".pane").forEach((p) => { p.hidden = p.id !== b.dataset.pane; });
  if (b.id === "tab-errors") b.classList.remove("alert");
}));
$("#lua").addEventListener("keydown", (e) => {
  if (e.key === "Enter" && (e.ctrlKey || e.metaKey)) { e.preventDefault(); call("control", "lua", e.target.value); }
});
$("#clear-errors").addEventListener("click", () => { call("control", "lua", "SIM.errors = {} SIM.errorsChanged = true"); $("#tab-errors").classList.remove("alert"); });
document.addEventListener("keydown", (e) => {
  if (e.key === "F5" && !e.ctrlKey) { e.preventDefault(); reloadUI(); }
});
window.addEventListener("beforeunload", saveVariables);

boot().then(() => requestAnimationFrame(loop));
