/**
 * Rekod Kesihatan Limfoma — pelayan segerak (Google Apps Script + Google Sheets)
 *
 * Cara pasang: lihat PANDUAN-ONLINE.md dalam repositori ini.
 * Ringkasnya: buka Google Sheet baharu → Sambungan (Extensions) → Apps Script,
 * tampal fail ini, kemudian Deploy → New deployment → Web app
 * (Execute as: Me, Who has access: Anyone) dan salin URL /exec.
 *
 * Data disimpan dalam 3 tab:
 *   Bilik  — senarai kod jemputan (satu kod = satu pesakit)
 *   Rekod  — semua rekod (satu baris = satu rekod; lajur "data" ialah JSON penuh)
 *   Profil — butiran pesakit bagi setiap kod
 * Jangan ubah susunan lajur atau padam lajur "data". Anda boleh melihat,
 * menapis dan mencetak data terus dalam Sheet.
 */

var HEADERS = {
  Bilik: ['kod', 'dicipta', 'oleh', 'pesakit'],
  Rekod: ['kod', 'id', 'rev', 'dipadam', 'dikemaskini', 'oleh', 'masa_rekod', 'jenis', 'ringkasan', 'data'],
  Profil: ['kod', 'rev', 'dikemaskini', 'oleh', 'data']
};
var CODE_CHARS = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

function doGet() {
  return out_({ ok: true, app: 'rekod-kesihatan', v: 1 });
}

function doPost(e) {
  var req;
  try {
    req = JSON.parse(e.postData.contents);
  } catch (err) {
    return out_({ ok: false, error: 'bad_request' });
  }
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(20000);
    switch (req.op) {
      case 'create': return out_(create_(req));
      case 'push': return out_(push_(req));
      case 'pull': return out_(pull_(req));
      default: return out_({ ok: false, error: 'bad_op' });
    }
  } catch (err) {
    return out_({ ok: false, error: String((err && err.message) || err) });
  } finally {
    try { lock.releaseLock(); } catch (x) {}
  }
}

/* ---------- operasi ---------- */

function create_(req) {
  var sh = sheet_('Bilik');
  var existing = colValues_(sh, 1);
  var code;
  do {
    code = '';
    for (var i = 0; i < 8; i++) code += CODE_CHARS.charAt(Math.floor(Math.random() * CODE_CHARS.length));
  } while (existing.indexOf(code) >= 0);
  sh.appendRow([code, new Date(), text_(req.by), text_(req.pesakit)]);
  return { ok: true, code: code };
}

function push_(req) {
  var code = checkCode_(req.code);
  var by = text_(req.by);
  var now = new Date();
  var rev = nextRev_();
  var sh = sheet_('Rekod');
  var last = sh.getLastRow();
  var idx = {};
  if (last > 1) {
    sh.getRange(2, 1, last - 1, 2).getValues().forEach(function (r, i) {
      if (String(r[0]) === code) idx[String(r[1])] = i + 2;
    });
  }
  var append = [];
  (req.records || []).forEach(function (rec) {
    if (!rec || !rec.id || !rec.data) return;
    var row = [code, String(rec.id), rev, false, now, by,
      rec.ts ? new Date(Number(rec.ts)) : '', text_(rec.label), text_(rec.sum), JSON.stringify(rec.data)];
    var at = idx[String(rec.id)];
    if (at) sh.getRange(at, 1, 1, row.length).setValues([row]);
    else { append.push(row); idx[String(rec.id)] = -1; }
  });
  if (append.length) sh.getRange(last + 1, 1, append.length, append[0].length).setValues(append);
  (req.deleted || []).forEach(function (id) {
    var at = idx[String(id)];
    if (at > 0) sh.getRange(at, 3, 1, 4).setValues([[rev, true, now, by]]);
  });
  if (req.profile && typeof req.profile === 'object') {
    var ps = sheet_('Profil');
    var prow = [code, rev, now, by, JSON.stringify(req.profile)];
    var codes = colValues_(ps, 1), pi = codes.indexOf(code);
    if (pi >= 0) ps.getRange(pi + 2, 1, 1, prow.length).setValues([prow]);
    else ps.appendRow(prow);
    var bs = sheet_('Bilik'), bi = colValues_(bs, 1).indexOf(code);
    if (bi >= 0 && req.profile.nama) bs.getRange(bi + 2, 4).setValue(text_(req.profile.nama));
  }
  setRev_(rev);
  return { ok: true, rev: rev };
}

function pull_(req) {
  var code = checkCode_(req.code);
  var since = Number(req.since) || 0;
  var records = [];
  var sh = sheet_('Rekod');
  var last = sh.getLastRow();
  if (last > 1) {
    sh.getRange(2, 1, last - 1, HEADERS.Rekod.length).getValues().forEach(function (r) {
      if (String(r[0]) !== code || !(Number(r[2]) > since)) return;
      var deleted = r[3] === true || String(r[3]).toUpperCase() === 'TRUE';
      var item = { id: String(r[1]), rev: Number(r[2]), deleted: deleted };
      if (!deleted) {
        try { item.data = JSON.parse(r[9]); } catch (err) { return; }
      }
      records.push(item);
    });
  }
  var profile = null;
  var ps = sheet_('Profil'), pl = ps.getLastRow();
  if (pl > 1) {
    ps.getRange(2, 1, pl - 1, HEADERS.Profil.length).getValues().forEach(function (r) {
      if (String(r[0]) === code && Number(r[1]) > since) {
        try { profile = JSON.parse(r[4]); } catch (err) {}
      }
    });
  }
  return { ok: true, rev: getRev_(), records: records, profile: profile };
}

/* ---------- utiliti ---------- */

function checkCode_(c) {
  var code = String(c || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  if (code.length !== 8 || colValues_(sheet_('Bilik'), 1).indexOf(code) < 0) throw new Error('kod_tidak_sah');
  return code;
}

function sheet_(name) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sh = ss.getSheetByName(name);
  if (!sh) {
    sh = ss.insertSheet(name);
    sh.getRange(1, 1, 1, HEADERS[name].length).setValues([HEADERS[name]]).setFontWeight('bold');
    sh.setFrozenRows(1);
    sh.getRange('A:B').setNumberFormat('@');
  }
  return sh;
}

function colValues_(sh, col) {
  var last = sh.getLastRow();
  if (last < 2) return [];
  return sh.getRange(2, col, last - 1, 1).getValues().map(function (r) { return String(r[0]); });
}

function getRev_() {
  return Number(PropertiesService.getScriptProperties().getProperty('rev')) || 0;
}
function nextRev_() { return getRev_() + 1; }
function setRev_(r) { PropertiesService.getScriptProperties().setProperty('rev', String(r)); }

// Teks paparan sahaja: elak ditafsir sebagai formula dalam Sheet
function text_(v) {
  var s = v == null ? '' : String(v).slice(0, 500);
  return /^[=+\-@]/.test(s) ? "'" + s : s;
}

function out_(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}
