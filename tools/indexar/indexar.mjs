/* =====================================================================
   Procesa en segundo plano las fotos que todavía no tienen caras,
   dorsales o colores de tabla. Lo corre GitHub Actions cada 15 minutos
   (.github/workflows/indexar.yml); también se puede correr a mano:
     SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… node indexar.mjs
   Replica lo que hace el panel en el navegador, con el mismo modelo de
   caras (face-api 1.7.15 y los pesos de vendor/face-api/model), así los
   descriptores son compatibles con la búsqueda por selfie.
   ===================================================================== */
import tf from '@tensorflow/tfjs-node';
import * as faceapi from '@vladmandic/face-api';
import Tesseract from 'tesseract.js';
import sharp from 'sharp';
import path from 'node:path';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const U = (process.env.SUPABASE_URL || '').replace(/\/$/, ''), K = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!U || !K) { console.log('Faltan los secretos SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY del repo: no se procesa nada.'); process.exit(0); }
const MAX_PHOTOS = +process.env.MAX_PHOTOS || 400;          // por corrida
const MAX_MS = (+process.env.MAX_MINUTES || 40) * 60000;     // corte por tiempo
const H = { apikey: K, Authorization: `Bearer ${K}` };
const MODEL = path.join(path.dirname(fileURLToPath(import.meta.url)), '../../vendor/face-api/model');

async function q(p, opt = {}) {
  const r = await fetch(`${U}/rest/v1/${p}`, { ...opt, headers: { ...H, 'Content-Type': 'application/json', Prefer: 'return=minimal', ...(opt.headers || {}) } });
  const t = await r.text(); if (!r.ok) throw new Error(`Supabase ${r.status}: ${t}`);
  return t ? JSON.parse(t) : null;
}
async function download(bucket, p) {
  const r = await fetch(`${U}/storage/v1/object/${bucket === 'previews' ? 'public/' : ''}${bucket}/${p}`, { headers: H });
  if (!r.ok) throw new Error(`No se pudo bajar ${bucket}/${p}: ${r.status}`);
  return Buffer.from(await r.arrayBuffer());
}
// Nucas, perfiles y caras borrosas: todas quedan cerca de este "centro basura" (ver index.html, FACE.isJunk)
const JUNK = JSON.parse(fs.readFileSync(path.join(MODEL, '..', 'centro-basura.json'), 'utf8')), JUNK_MIN = 0.40;
const isJunk = d => { let s = 0; for (let i = 0; i < 128; i++) { const x = d[i] - JUNK[i]; s += x * x; } return Math.sqrt(s) < JUNK_MIN; };
const vec = d => '[' + Array.from(d).map(v => v.toFixed(6)).join(',') + ']';

/* ---------- imagen ---------- */
// Con sharp se respeta la orientación de la cámara (fotos verticales), igual que el navegador
async function decode(buf) {
  const { data, info } = await sharp(buf).rotate().removeAlpha().raw().toBuffer({ resolveWithObject: true });
  return tf.tensor3d(new Int32Array(data), [info.height, info.width, 3], 'int32');
}
function fit(img, maxSide) { // achica sin agrandar, como toCanvas() del navegador
  const [h, w] = img.shape, s = Math.min(1, maxSide / Math.max(w, h));
  // tf.tidy libera los intermedios (resize y round): sin esto se pierden ~50–90 MB por foto
  return tf.tidy(() => s === 1 ? img.clone() : tf.image.resizeBilinear(img, [Math.round(h * s), Math.round(w * s)]).round().toInt());
}

/* ---------- caras: igual que FACE.detectAll() ---------- */
function iou(a, b) {
  const x1 = Math.max(a.x, b.x), y1 = Math.max(a.y, b.y), x2 = Math.min(a.x + a.w, b.x + b.w), y2 = Math.min(a.y + a.h, b.y + b.h);
  const i = Math.max(0, x2 - x1) * Math.max(0, y2 - y1); return i / (a.w * a.h + b.w * b.h - i || 1);
}
async function detectFaces(img, tiles) {
  const c = fit(img, tiles ? 2400 : 1600), [ch, cw] = c.shape;
  const opt = new faceapi.SsdMobilenetv1Options({ minConfidence: 0.5, maxResults: 30 });
  const regions = [[0, 0, cw, ch]];
  if (tiles) {
    const tw = Math.round(cw * .6), th = Math.round(ch * .6);
    for (const [x, y] of [[0, 0], [cw - tw, 0], [0, ch - th], [cw - tw, ch - th]]) regions.push([x, y, tw, th]);
  }
  const found = [];
  for (const [x, y, w, h] of regions) {
    const input = tf.tidy(() => tf.slice(c, [y, x, 0], [h, w, 3]).toFloat()); // sin tidy, el recorte intermedio quedaba en memoria
    const res = await faceapi.detectAllFaces(input, opt).withFaceLandmarks().withFaceDescriptors();
    input.dispose();
    for (const r of res) {
      const b = r.detection.box;
      if (b.width < 24) continue; // demasiado chica: descriptor poco confiable
      if (isJunk(r.descriptor)) continue; // nuca, perfil o borrosa: no sirve para buscar
      const box = { x: (b.x + x) / cw, y: (b.y + y) / ch, w: b.width / cw, h: b.height / ch };
      const dup = found.find(f => iou(f.box, box) > .4);
      if (dup) { if (r.detection.score > dup.score) Object.assign(dup, { box, score: r.detection.score, descriptor: r.descriptor }); continue; }
      found.push({ box, score: r.detection.score, descriptor: r.descriptor });
    }
  }
  c.dispose();
  return found;
}

/* ---------- colores de tabla: misma lógica que boardColorsFromPixels() de index.html ----------
   (copiada tal cual; si se cambia allá, cambiarla acá) */
const COLOR_KEYS = ['rojo', 'naranja', 'amarillo', 'verde', 'azul', 'violeta'], WARM = 3; // los 3 primeros son cálidos
function boardColorsFromPixels(d, W, H) { // d: RGBA o RGB plano, de W×H
  const step = d.length / (W * H), lab = new Int8Array(W * H).fill(-1);
  for (let i = 0; i < W * H; i++) {
    const r = d[i * step] / 255, g = d[i * step + 1] / 255, b = d[i * step + 2] / 255, mx = Math.max(r, g, b), ch = mx - Math.min(r, g, b);
    const sat = mx ? ch / mx : 0;
    if (mx < .3 || sat < .45) continue;
    let hue = mx === r ? 60 * (((g - b) / ch) % 6) : mx === g ? 60 * ((b - r) / ch + 2) : 60 * ((r - g) / ch + 4);
    if (hue < 0) hue += 360;
    const k = hue < 12 || hue >= 340 ? 0 : hue < 38 ? 1 : hue < 65 ? 2 : hue < 165 ? 3 : hue < 255 ? 4 : 5;
    if (k <= 1 && sat < .6) continue; // la piel es naranja/rojiza poco saturada
    lab[i] = k;
  }
  const y0 = Math.floor(H * .2), seen = new Uint8Array(W * H), found = new Array(6).fill(0), stack = [];
  for (let start = y0 * W; start < W * H; start++) {
    const k0 = lab[start]; if (k0 < 0 || seen[start]) continue;
    const warm = k0 < WARM, same = k => warm ? k >= 0 && k < WARM : k === k0;
    const pts = []; seen[start] = 1; stack.push(start);
    while (stack.length) {
      const i = stack.pop(); pts.push(i);
      const x = i % W, y = (i - x) / W;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        const nx = x + dx, ny = y + dy, j = ny * W + nx;
        if (ny >= y0 && ny < H && nx >= 0 && nx < W && !seen[j] && same(lab[j])) { seen[j] = 1; stack.push(j); }
      }
    }
    const n = pts.length; if (n < W * H * .0015) continue;
    let mx = 0, my = 0; for (const i of pts) { mx += i % W; my += (i / W) | 0; } mx /= n; my /= n;
    let sxx = 0, syy = 0, sxy = 0;
    for (const i of pts) { const dx = i % W - mx, dy = ((i / W) | 0) - my; sxx += dx * dx; syy += dy * dy; sxy += dx * dy; }
    sxx /= n; syy /= n; sxy /= n;
    const t = Math.sqrt(((sxx - syy) / 2) ** 2 + sxy ** 2), l1 = (sxx + syy) / 2 + t, l2 = Math.max(1e-6, (sxx + syy) / 2 - t);
    if (Math.sqrt(l1 / l2) < 2.6 || 4 * Math.sqrt(l1) < W * .12) continue;
    if (warm && Math.abs(0.5 * Math.atan2(2 * sxy, sxx - syy) * 180 / Math.PI) > 40) continue;
    const cnt = new Array(6).fill(0); for (const i of pts) cnt[lab[i]]++;
    found[cnt.indexOf(Math.max(...cnt))] += n; // el color que más ocupa la mancha
  }
  return found.map((v, k) => [k, v]).filter(([, v]) => v).sort((a, b) => b[1] - a[1]).slice(0, 3).map(([k]) => COLOR_KEYS[k]);
}
function detectColors(img) {
  const s = fit(img, 200), [h, w] = s.shape, d = s.dataSync(); s.dispose();
  return boardColorsFromPixels(d, w, h);
}

/* ---------- dorsales: igual que BIB.detect() ---------- */
let ocr = null;
async function detectBibs(img) {
  if (!ocr) {
    ocr = await Tesseract.createWorker('eng');
    await ocr.setParameters({ tessedit_char_whitelist: '0123456789', tessedit_pageseg_mode: '11' });
  }
  const c = fit(img, 2000), H2 = c.shape[0];
  const jpg = Buffer.from(await tf.node.encodeJpeg(c, 'rgb', 92)); c.dispose();
  const { data } = await ocr.recognize(jpg);
  const out = [];
  for (const w of data.words || []) {
    const t = (w.text || '').replace(/\D/g, ''), h = w.bbox.y1 - w.bbox.y0;
    if (!t || t.length > 4 || /^(19|20)\d\d$/.test(t) || /^0/.test(t) || h < H2 * .012) continue;
    if (w.confidence < (t.length === 1 ? 97 : 80) || out.includes(t)) continue;
    out.push(t);
  }
  return out.slice(0, 4);
}

/* ---------- corrida ---------- */
const t0 = Date.now();
const pend = await q(`photos?or=(faces_indexed.is.false,bibs_indexed.is.false,colors_indexed.is.false)&select=id,event_id,thumb_path,original_path,bibs,faces_indexed,bibs_indexed,colors_indexed,events(kind)&order=created_at.asc&limit=${MAX_PHOTOS}`, { headers: { Prefer: '' } });
console.log(`${pend.length} fotos pendientes`);
if (!pend.length) process.exit(0);

await faceapi.nets.ssdMobilenetv1.loadFromDisk(MODEL);
await faceapi.nets.faceLandmark68Net.loadFromDisk(MODEL);
await faceapi.nets.faceRecognitionNet.loadFromDisk(MODEL);

let done = 0, faces = 0, withBibs = 0, fail = 0;
for (const p of pend) {
  if (Date.now() - t0 > MAX_MS) { console.log('Corte por tiempo; sigue en la próxima corrida.'); break; }
  const competencia = (p.events || {}).kind !== 'evento';
  let img = null;
  try {
    const patch = {};
    if (!p.faces_indexed || !p.bibs_indexed) img = await decode(await download('originals', p.original_path));
    if (!p.faces_indexed) {
      const f = await detectFaces(img, competencia);
      await q(`faces?photo_id=eq.${p.id}`, { method: 'DELETE' });
      if (f.length) await q('faces', { method: 'POST', body: JSON.stringify(f.map(x => ({ photo_id: p.id, event_id: p.event_id, embedding: vec(x.descriptor), box: [x.box.x, x.box.y, x.box.w, x.box.h] }))) });
      Object.assign(patch, { faces_indexed: true, faces_count: f.length }); faces += f.length;
    }
    if (!p.bibs_indexed) {
      const got = competencia ? await detectBibs(img) : []; // en eventos sociales no hay dorsales
      Object.assign(patch, { bibs: [...new Set([...(p.bibs || []), ...got])], bibs_indexed: true }); if (got.length) withBibs++;
    }
    if (!p.colors_indexed) {
      const th = await decode(await download('previews', p.thumb_path));
      Object.assign(patch, { colors: detectColors(th), colors_indexed: true }); th.dispose();
    }
    await q(`photos?id=eq.${p.id}`, { method: 'PATCH', body: JSON.stringify(patch) });
  } catch (e) { console.error(p.id, e.message); fail++; }
  finally { if (img) img.dispose(); }
  if (++done % 20 === 0) console.log(`${done}/${pend.length} · ${faces} caras · ${withBibs} con dorsal${fail ? ` · ${fail} con error` : ''}`);
}
if (ocr) await ocr.terminate();
console.log(`Listo: ${done} fotos · ${faces} caras · ${withBibs} con dorsal · ${fail} con error · ${Math.round((Date.now() - t0) / 1000)} s`);
