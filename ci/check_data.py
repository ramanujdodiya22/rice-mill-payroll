import json
import os
import sqlite3
import sys
import uuid
from pathlib import Path

root = Path(os.environ['APPDATA'])
snapshot = Path(os.environ['RUNNER_TEMP']) / 'payroll-before.json'
files = list(root.rglob('rice_mill_payroll.sqlite'))
if len(files) != 1:
    raise RuntimeError(f'Expected exactly one test database, found {len(files)}')
path = files[0]
with sqlite3.connect(path.as_uri() + '?mode=rw', uri=True) as db:
    if db.execute('PRAGMA integrity_check').fetchall() != [('ok',)] or db.execute('PRAGMA foreign_key_check').fetchone():
        raise RuntimeError('Invalid payroll database')
    if sys.argv[1] == 'seed':
        result = db.execute('UPDATE workers SET name=? WHERE rowid=(SELECT min(rowid) FROM workers)',
                            ('Upgrade test ' + uuid.uuid4().hex,))
        if result.rowcount != 1:
            raise RuntimeError('Missing sample worker')
    rows = db.execute('SELECT worker_code,name FROM workers ORDER BY worker_code').fetchall()
    state = json.dumps([str(path), rows])
    if sys.argv[1] == 'seed':
        snapshot.write_text(state)
    elif snapshot.read_text() != state:
        raise RuntimeError('Upgrade lost or changed worker data or database path')
