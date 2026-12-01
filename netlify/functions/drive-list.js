// GET /.netlify/functions/drive-list?folder=<link o id de la carpeta>
// Solo para el admin. Lista una carpeta de Drive compartida como "Cualquier
// persona con el enlace": nombre, fotos y subcarpetas. Las fotos después las
// baja el navegador directo de drive.usercontent.google.com (permite CORS).
const { json, isAdmin } = require('../lib/supa');

const ENTRY = /<div class="flip-entry" id="entry-([\w-]+)"[\s\S]*?<a href="([^"]+)"[\s\S]*?\/type\/([^"]+)"[\s\S]*?class="flip-entry-title">([^<]*)</g;
const unescape = (s) => s.replace(/&amp;/g, '&').replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').trim();

exports.handler = async (e) => {
  try {
    if (!(await isAdmin(e.headers.authorization))) return json(401, { error: 'Solo para el panel del fotógrafo' });
    const raw = ((e.queryStringParameters || {}).folder || '').trim();
    const m = /folders\/([\w-]{10,})/.exec(raw) || /[?&]id=([\w-]{10,})/.exec(raw) || /^([\w-]{10,})$/.exec(raw);
    if (!m) return json(400, { error: 'Pegá el link de una carpeta de Drive' });
    const r = await fetch(`https://drive.google.com/embeddedfolderview?id=${m[1]}`);
    if (!r.ok) return json(404, { error: 'No pude abrir la carpeta. Fijate que esté compartida como "Cualquier persona con el enlace".' });
    const cs = (/charset=([\w-]+)/i.exec(r.headers.get('content-type') || '') || [])[1] || 'utf-8';
    const html = new TextDecoder(cs).decode(await r.arrayBuffer());
    const files = [], folders = [];
    for (const [, id, href, type, title] of html.matchAll(ENTRY)) {
      const name = unescape(title);
      if (/\/drive\/folders\//.test(href) || /folder/.test(type)) folders.push({ id, name });
      else if (/^image\//.test(type)) files.push({ id, name, type });
    }
    const name = unescape((/<title>([^<]*)<\/title>/.exec(html) || [])[1] || '');
    if (!files.length && !folders.length && !/flip-entries/.test(html)) return json(404, { error: 'No pude leer la carpeta. Fijate que esté compartida como "Cualquier persona con el enlace".' });
    files.sort((a, b) => a.name.localeCompare(b.name, 'es', { numeric: true }));
    return json(200, { id: m[1], name, files, folders });
  } catch (err) {
    console.error(err);
    return json(500, { error: 'No se pudo leer la carpeta de Drive' });
  }
};
