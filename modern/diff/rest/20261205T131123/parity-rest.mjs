// Runner de paridad REST: mismas peticiones crudas a PHP 3.5.2 (php -S + router) y a la implementacion Node.
// Uso: node parity-rest.mjs <dir_evidencia> <puerto_php> <puerto_node>
// Compara status, cabeceras normalizadas y cuerpo normalizado. Escribe bytes crudos de ambos lados.
import net from 'node:net';
import { mkdirSync, writeFileSync, copyFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const [OUT, PHP_PORT, NODE_PORT] = [process.argv[2], Number(process.argv[3]), Number(process.argv[4])];
const PREFIX = '/toba_referencia/3.5/rest';
const AUTH_OK = 'Basic ' + Buffer.from('parrest:parsintetico').toString('base64');
const AUTH_BAD = 'Basic ' + Buffer.from('parrest:incorrecta').toString('base64');
const JSON_CT = 'application/json';

// Casos: id, contrato, metodo, ruta (relativa a la API), auth (ok|none|bad), cuerpo (string o undefined), captura (guarda .id)
const CASOS = [
  ['C01', 'autenticacion', 'GET', '/personas', 'none'],
  ['C02', 'autenticacion', 'GET', '/personas', 'bad'],
  ['C03', 'autenticacion', 'GET', '/personas', 'ok'],
  ['C04', 'paginado_headers', 'GET', '/personas', 'ok'],
  ['C05', 'paginado_headers', 'GET', '/personas?limit=1&page=2', 'ok'],
  ['C06', 'filtros_listado', 'GET', '/personas?nombre=contiene;Hor', 'ok'],
  ['C07', 'errores_listado', 'GET', '/personas?nombre=sinpuntoycoma', 'ok'],
  ['C08', 'errores_listado', 'GET', '/personas?limit=abc', 'ok'],
  ['C09', 'serializacion_recurso', 'GET', '/personas/1', 'ok'],
  ['C10', 'errores_recurso', 'GET', '/personas/999999', 'ok'],
  ['C11', 'errores_recurso', 'GET', '/personas/abc', 'ok'],
  ['C12', 'serializacion_recurso', 'GET', '/personas/confoto', 'ok'],
  ['C13', 'serializacion_recurso', 'GET', '/personas/1/juegos', 'ok'],
  ['C14', 'escritura', 'POST', '/personas', 'ok', '{"nombre":"SintetiUno","fecha_nacimiento":"1999-01-02"}', 'ID'],
  ['C15', 'escritura', 'POST', '/personas', 'ok', '{"nombre":"","fecha_nacimiento":"2001-02-30"}'],
  ['C16', 'escritura', 'POST', '/personas', 'ok', '{"nombre":"X","campo_no_declarado":1}'],
  ['C17', 'escritura', 'POST', '/personas', 'ok', '{"nombre":'],
  ['C18', 'serializacion_recurso', 'GET', '/personas/{ID}', 'ok'],
  ['C19', 'escritura', 'PUT', '/personas/{ID}', 'ok', '{"nombre":"SintetiDos"}'],
  ['C20', 'escritura', 'PUT', '/personas/{ID}', 'ok', '{"campo_no_declarado":1}'],
  ['C21', 'errores_recurso', 'PUT', '/personas/999999', 'ok', '{"nombre":"x"}'],
  ['C22', 'escritura', 'DELETE', '/personas/{ID}', 'ok'],
  ['C23', 'errores_recurso', 'GET', '/personas/{ID}', 'ok'],
  ['C24', 'errores_recurso', 'DELETE', '/personas/999999', 'ok'],
  ['C25', 'errores_ruta', 'GET', '/personas/1/zzz', 'ok'],
  ['C26', 'errores_ruta', 'PATCH', '/personas', 'ok'],
];

const IGNORAR = new Set(['date', 'host', 'connection', 'x-powered-by', 'content-length', 'server', 'transfer-encoding']);

function rawRequest(port, method, reqPath, headers, bodyStr) {
  return new Promise((resolve, reject) => {
    const body = bodyStr === undefined ? Buffer.alloc(0) : Buffer.from(bodyStr, 'utf8');
    const lines = [`${method} ${reqPath} HTTP/1.1`, `Host: 127.0.0.1:${port}`, 'Connection: close'];
    for (const [k, v] of Object.entries(headers)) lines.push(`${k}: ${v}`);
    if (body.length) lines.push(`Content-Length: ${body.length}`);
    const head = Buffer.from(lines.join('\r\n') + '\r\n\r\n', 'utf8');
    const sock = net.connect(port, '127.0.0.1');
    const chunks = [];
    const timer = setTimeout(() => { sock.destroy(); reject(new Error('timeout ' + reqPath)); }, 20000);
    sock.on('connect', () => sock.end(Buffer.concat([head, body])));
    sock.on('data', (c) => chunks.push(c));
    sock.on('end', () => { clearTimeout(timer); resolve({ bytes: Buffer.concat(chunks), request: head.toString('utf8') + body.toString('utf8') }); });
    sock.on('error', (e) => { clearTimeout(timer); reject(e); });
  });
}

function dechunk(b) {
  const partes = [];
  let i = 0;
  for (;;) {
    const e = b.indexOf('\r\n', i);
    if (e < 0) break;
    const size = parseInt(b.subarray(i, e).toString('latin1'), 16);
    if (!size) break;
    partes.push(b.subarray(e + 2, e + 2 + size));
    i = e + 2 + size + 2;
  }
  return Buffer.concat(partes);
}

function parseRaw(buf) {
  const sep = buf.indexOf('\r\n\r\n');
  if (sep < 0) return { status: null, headers: [], malformed: [], body: Buffer.alloc(0), error: 'sin_separador_cabeceras' };
  const lineas = buf.subarray(0, sep).toString('latin1').split('\r\n');
  const statusLine = lineas.shift();
  const m = /^HTTP\/1\.[01] (\d{3})/.exec(statusLine);
  const headers = [];
  const malformed = [];
  for (const l of lineas) {
    const i = l.indexOf(':');
    if (i < 0) malformed.push(l);
    else headers.push([l.slice(0, i).trim().toLowerCase(), l.slice(i + 1).trim()]);
  }
  let body = buf.subarray(sep + 4);
  const te = headers.find(([k]) => k === 'transfer-encoding');
  if (te && /chunked/i.test(te[1])) body = dechunk(body);
  return { status: m ? Number(m[1]) : null, statusLine, headers, malformed, body };
}

function maskIds(v) {
  if (Array.isArray(v)) return v.map(maskIds);
  if (v && typeof v === 'object') {
    const o = {};
    for (const [k, x] of Object.entries(v)) o[k] = k === 'id' && (typeof x === 'number' || (typeof x === 'string' && /^\d+$/.test(x))) ? '<ID>' : maskIds(x);
    return o;
  }
  return v;
}
function canon(v) {
  if (Array.isArray(v)) return v.map(canon);
  if (v && typeof v === 'object') return Object.fromEntries(Object.keys(v).sort().map((k) => [k, canon(v[k])]));
  return v;
}
function normBody(buf, status) {
  // 204 No Content: PHP escribe "" en el cuerpo; se normaliza a vacio (sin contenido que comparar).
  if (status === 204) return { kind: 'vacio', value: '' };
  const t = buf.toString('utf8').trim();
  if (!t) return { kind: 'vacio', value: '' };
  try { return { kind: 'json', value: JSON.stringify(canon(maskIds(JSON.parse(t)))) }; }
  catch { return { kind: 'texto', value: t.replace(/\r/g, '') }; }
}
function normHeaders(p) {
  const get = (name) => p.headers.filter(([k]) => k === name).map(([, v]) => v);
  const ct = get('content-type')[0];
  return {
    'content-type(media)': ct ? ct.split(';')[0].trim().toLowerCase() : null,
    'cantidad-registros': get('cantidad-registros')[0] ?? null,
    'www-authenticate(presente)': get('www-authenticate').length > 0,
    'api-version': get('api-version')[0] ?? null,
    'lineas_cabecera_malformadas': p.malformed.length,
  };
}

async function correr(side, port, idsSide) {
  const res = [];
  for (const [id, contrato, method, rutaRaw, auth, bodyRaw, captura] of CASOS) {
    const ruta = rutaRaw.replace('{ID}', idsSide.id ?? 'SIN_ID');
    const headers = {};
    if (auth === 'ok') headers.Authorization = AUTH_OK;
    if (auth === 'bad') headers.Authorization = AUTH_BAD;
    if (bodyRaw !== undefined) headers['Content-Type'] = JSON_CT;
    const { bytes, request } = await rawRequest(port, method, PREFIX + ruta, headers, bodyRaw);
    const p = parseRaw(bytes);
    const dir = path.join(OUT, side);
    mkdirSync(dir, { recursive: true });
    writeFileSync(path.join(dir, `${id}.request.txt`), request);
    writeFileSync(path.join(dir, `${id}.response.raw`), bytes);
    if (captura === 'ID' && p.status === 201) {
      try { idsSide.id = JSON.parse(p.body.toString('utf8')).id; } catch { /* sin id */ }
    }
    res.push({ id, contrato, method, ruta, status: p.status, headers: normHeaders(p), body: normBody(p.body, p.status), statusLine: p.statusLine, raw: p });
  }
  return res;
}

function comparar(a, b) {
  const difs = [];
  if (a.status !== b.status) difs.push(`status ${a.status} != ${b.status}`);
  const ha = normHeaders(a.raw), hb = normHeaders(b.raw);
  for (const k of Object.keys(ha)) if (JSON.stringify(ha[k]) !== JSON.stringify(hb[k])) difs.push(`${k} ${JSON.stringify(ha[k])} != ${JSON.stringify(hb[k])}`);
  if (a.body.kind !== b.body.kind || a.body.value !== b.body.value) difs.push('cuerpo');
  return difs;
}

const phpIds = {}, nodeIds = {};
const php = await correr('php', PHP_PORT, phpIds);
const node = await correr('node', NODE_PORT, nodeIds);
const filas = [];
let pass = 0, diff = 0;
for (let i = 0; i < php.length; i++) {
  const difs = comparar(php[i], node[i]);
  const estado = difs.length === 0 ? 'PASS' : 'DIFF';
  if (estado === 'PASS') pass++; else diff++;
  filas.push([php[i].id, php[i].contrato, `${php[i].method} ${php[i].ruta}`, php[i].status, node[i].status, estado, difs.join(' ; ') || '-', php[i].statusLine, node[i].statusLine]);
}
const tsv = ['caso\tcontrato\tpeticion\tstatus_php\tstatus_node\tveredicto\tdiferencias\tstatus_line_php\tstatus_line_node']
  .concat(filas.map((f) => f.map((x) => String(x).replace(/\t/g, ' ')).join('\t'))).join('\n') + '\n';
writeFileSync(path.join(OUT, 'SUMMARY.tsv'), tsv);
const detalle = php.map((a, i) => ({ caso: a.id, contrato: a.contrato, php: { status: a.status, headers: normHeaders(a.raw), body: a.body }, node: { status: node[i].status, headers: normHeaders(node[i].raw), body: node[i].body } }));
writeFileSync(path.join(OUT, 'DETALLE-normalizado.json'), JSON.stringify(detalle, null, 2) + '\n');
copyFileSync(fileURLToPath(import.meta.url), path.join(OUT, 'parity-rest.mjs'));
console.log(tsv);
console.log(`TOTAL ${php.length} PASS ${pass} DIFF ${diff}`);
