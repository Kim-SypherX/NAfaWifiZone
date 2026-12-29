const crypto = require('crypto');

/**
 * Hachage de mot de passe "MD5-crypt" ($1$sel$...) : format des comptes dans le
 * system.cfg des antennes Ubiquiti airOS (users.1.password). Algorithme de Poul-Henning Kamp.
 */
const ITOA64 = './0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

function to64(v, n) {
  let s = '';
  for (let i = 0; i < n; i++) {
    s += ITOA64[v & 0x3f];
    v >>= 6;
  }
  return s;
}

function md5(...parts) {
  const h = crypto.createHash('md5');
  parts.forEach((p) => h.update(p));
  return h.digest();
}

function randomSalt() {
  return [...crypto.randomBytes(8)].map((b) => ITOA64[b % 64]).join('');
}

function md5crypt(password, salt = randomSalt()) {
  const pw = Buffer.from(String(password));
  const sl = Buffer.from(String(salt).slice(0, 8));
  const magic = Buffer.from('$1$');

  let fin = md5(pw, sl, pw);
  const ctx = [pw, magic, sl];
  for (let pl = pw.length; pl > 0; pl -= 16) ctx.push(fin.subarray(0, Math.min(16, pl)));
  for (let i = pw.length; i; i >>= 1) ctx.push(i & 1 ? Buffer.from([0]) : pw.subarray(0, 1));
  fin = md5(...ctx);

  for (let i = 0; i < 1000; i++) {
    const parts = [];
    parts.push(i & 1 ? pw : fin);
    if (i % 3) parts.push(sl);
    if (i % 7) parts.push(pw);
    parts.push(i & 1 ? fin : pw);
    fin = md5(...parts);
  }

  const f = fin;
  const out = to64((f[0] << 16) | (f[6] << 8) | f[12], 4)
    + to64((f[1] << 16) | (f[7] << 8) | f[13], 4)
    + to64((f[2] << 16) | (f[8] << 8) | f[14], 4)
    + to64((f[3] << 16) | (f[9] << 8) | f[15], 4)
    + to64((f[4] << 16) | (f[10] << 8) | f[5], 4)
    + to64(f[11], 2);
  return `$1$${sl.toString()}$${out}`;
}

module.exports = { md5crypt };
