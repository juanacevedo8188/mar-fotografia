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
const vec = d => '[' + Array.from(d).map(v => v.toFixed(6)).join(',') + ']';

/* ---------- imagen ---------- */
// Con sharp se respeta la orientación de la cámara (fotos verticales), igual que el navegador
async function decode(buf) {
  const { data, info } = await sharp(buf).rotate().removeAlpha().raw().toBuffer({ resolveWithObject: true });
  return tf.tensor3d(new Int32Array(data), [info.height, info.width, 3], 'int32');
}
function fit(img, maxSide) { // achica sin agrandar, como toCanvas() del navegador
  const [h, w] = img.shape, s = Math.min(1, maxSide / Math.max(w, h));
  return s === 1 ? img.clone() : tf.image.resizeBilinear(img, [Math.round(h * s), Math.round(w * s)]).round().toInt();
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
    const input = tf.slice(c, [y, x, 0], [h, w, 3]).toFloat();
    const res = await faceapi.detectAllFaces(input, opt).withFaceLandmarks().withFaceDescriptors();
    input.dispose();
    for (const r of res) {
      const b = r.detection.box;
      if (b.width < 24) continue; // demasiado chica: descriptor poco confiable
      const box = { x: (b.x + x) / cw, y: (b.y + y) / ch, w: b.width / cw, h: b.height / ch };
      const dup = found.find(f => iou(f.box, box) > .4);
      if (dup) { if (r.detection.score > dup.score) Object.assign(dup, { box, score: r.detection.score, descriptor: r.descriptor }); continue; }
      found.push({ box, score: r.detection.score, descriptor: r.descriptor });
    }
  }
  c.dispose();
  return found;
}

/* ---------- colores de tabla: igual que detectColors() ---------- */
function detectColors(img) {
  const s = fit(img, 120), [h, w] = s.shape, y0 = Math.floor(h * .25);
  const d = tf.slice(s, [y0, 0, 0], [h - y0, w, 3]).dataSync(); s.dispose();
  const cnt = {}; let n = 0;
  for (let i = 0; i < d.length; i += 3) {
    const r = d[i] / 255, g = d[i + 1] / 255, b = d[i + 2] / 255, mx = Math.max(r, g, b), mn = Math.min(r, g, b), chr = mx - mn;
    n++;
    const sat = mx ? chr / mx : 0;
    if (mx < .35 || sat < .5) continue;
    let hue = chr === 0 ? 0 : mx === r ? 60 * (((g - b) / chr) % 6) : mx === g ? 60 * ((b - r) / chr + 2) : 60 * ((r - g) / chr + 4);
    if (hue < 0) hue += 360;
    const k = hue < 12 || hue >= 340 ? 'rojo' : hue < 38 ? 'naranja' : hue < 65 ? 'amarillo' : hue < 165 ? 'verde' : hue < 205 ? 'celeste' : hue < 255 ? 'azul' : 'violeta';
    if ((k === 'rojo' || k === 'naranja') && sat < .6) continue;
    cnt[k] = (cnt[k] || 0) + 1;
  }
  return Object.entries(cnt).filter(([, v]) => v / n > .025).sort((a, b) => b[1] - a[1]).slice(0, 3).map(([k]) => k);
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
