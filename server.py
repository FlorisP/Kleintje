"""Kleintje family service. Run behind HTTPS on a trusted network."""
import hashlib
import json
import os
import secrets
import sqlite3
import time
from datetime import datetime
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

BASE = os.path.dirname(os.path.abspath(__file__))
DB = os.environ.get("KLEINTJE_DB", os.environ.get("REINTJE_DB", os.path.join(BASE, "family.sqlite")))
LIMIT = 4_000_000


def digest(secret):
    return hashlib.sha256(secret.encode()).hexdigest()


def ticket(db, family, role, expiry, since):
    secret = secrets.token_urlsafe(24)
    db.execute("INSERT INTO keys VALUES(?,?,?,?,?)",
               (digest(secret), family, role, expiry, since))
    return secret


def recent(entry, since):
    return datetime.fromisoformat(entry['at'].replace('Z', '+00:00')).timestamp() >= since


def api(db, route, key, payload):
    if route == 'status':
        return 200, {'service': 'reintje'}
    now = int(time.time())
    db.execute("BEGIN IMMEDIATE")
    db.execute("DELETE FROM keys WHERE expiry<=?", (now,))
    if route == 'create':
        family = secrets.token_hex(16)
        db.execute("INSERT INTO families VALUES(?,?,0)",
                   (family, json.dumps(payload['log'])))
        return 200, dict(key=ticket(db, family, 'owner', 2**40, 0))
    row = db.execute("SELECT family,role,expiry,since FROM keys WHERE id=?",
                     (digest(key),)).fetchone()
    if not row:
        return 403, {}
    family, role, expiry, since = row
    if role.startswith('invite-'):
        if route != 'join':
            return 403, {}
        db.execute("DELETE FROM keys WHERE id=?", (digest(key),))
        kind = role[7:]
        return 200, dict(key=ticket(db, family, kind,
                                    now+43200 if kind == 'guest' else 2**40,
                                    now-86400 if kind == 'guest' else 0))
    if route == 'leave' and role != 'owner':
        db.execute("DELETE FROM keys WHERE id=?", (digest(key),))
        return 200, {}
    if role == 'owner':
        if route == 'invite' and payload['role'] in ('guest', 'parent'):
            return 200, dict(code=ticket(db, family, 'invite-'+payload['role'], now+900, 0))
        if route in ('revoke', 'delete'):
            db.execute("DELETE FROM keys WHERE family=? AND role!='owner'", (family,))
            if route == 'delete':
                db.execute("DELETE FROM keys WHERE family=?", (family,))
                db.execute("DELETE FROM families WHERE id=?", (family,))
            return 200, {}
    if route not in ('read', 'write'):
        return 403, {}
    data, revision = db.execute("SELECT data,revision FROM families WHERE id=?",
                                (family,)).fetchone()
    log = json.loads(data)
    if route == 'write':
        if payload['revision'] != revision:
            return 409, {}
        updated = payload['log']
        if role == 'guest':
            old = [e for e in log['entries'] if recent(e, since)]
            incoming = updated['entries']
            added = incoming[len(old):]
            if (updated['goal'] != log['goal'] or incoming[:len(old)] != old
                    or len(added) > 1 or any(not recent(e, since) for e in added)):
                return 422, {}
            volume = updated.get('pickedMl') if updated.get('made') else None
            if volume is not None and (type(volume) is not int or not 1 <= volume <= 9999):
                return 422, {}
            for key in ('sleepType', 'sleepNote', 'bottleNote'):
                log[key] = updated.get(key)
            log['pickedMl'] = volume
            log['entries'].extend(added)
            for k in ('made', 'sip', 'asleep'):
                log[k] = updated[k]
        else:
            log = updated
        revision += 1
        db.execute("UPDATE families SET data=?,revision=? WHERE id=?",
                   (json.dumps(log), revision, family))
    if role == 'guest':
        log['entries'] = [e for e in log['entries'] if recent(e, since)]
        log['stock'] = []
        log['note'] = ''
    return 200, dict(log=log, revision=revision, role=role, expiry=expiry)


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kw):
        super().__init__(*args, directory=os.path.join(BASE, 'build/web'), **kw)

    def do_POST(self):
        size = int(self.headers.get('Content-Length', 0))
        if (not self.path.startswith('/api/') or size > LIMIT or size < 2
                or self.headers.get_content_type() != 'application/json'):
            self.send_error(400)
            return
        try:
            body = json.loads(self.rfile.read(size))
            secret = self.headers.get('Authorization', '').removeprefix('Bearer ')
            with sqlite3.connect(DB) as db:
                status, result = api(db, self.path[5:], secret, body)
        except (ValueError, KeyError, TypeError, AttributeError):
            status, result = 400, {}
        output = json.dumps(result).encode()
        self.send_response(status)
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(output)))
        self.end_headers()
        self.wfile.write(output)


def setup():
    os.umask(0o077)
    with sqlite3.connect(DB) as db:
        db.executescript("""
        CREATE TABLE IF NOT EXISTS families(id TEXT PRIMARY KEY,data TEXT,revision INTEGER);
        CREATE TABLE IF NOT EXISTS keys(id TEXT PRIMARY KEY,family TEXT,role TEXT,expiry INTEGER,since INTEGER);
        """)


if __name__ == '__main__':
    setup()
    ThreadingHTTPServer((os.getenv("KLEINTJE_BIND", os.getenv("REINTJE_BIND","0.0.0.0")), int(os.getenv('PORT','3000'))), Handler).serve_forever()

