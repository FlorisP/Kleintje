import os
import sqlite3
import tempfile
import unittest
from datetime import datetime, timezone
from unittest.mock import patch
import server


class FamilyTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        server.DB = os.path.join(temp.name, 'test.sqlite')
        server.setup()
        self.log = dict(entries=[dict(at="2020-01-01T00:00:00.000Z")],
                        goal=300, stock=[{'ml':100}], note='private',
                        made=None, sip=None, asleep=None)
        self.owner = self.call('create', '', log=self.log)['key']

    def call(self, path, key, status=200, **body):
        with sqlite3.connect(server.DB) as db:
            code, result = server.api(db, path, key, body)
        self.assertEqual(code, status)
        return result

    def join(self, role):
        code = self.call('invite', self.owner, role=role)['code']
        key = self.call('join', code)['key']
        self.call('join', code, 403)
        return key

    def test_guest(self):
        guest = self.join('guest')
        data = self.call('read', guest)['log']
        self.assertEqual((data['entries'], data['stock'], data['note']), ([], [], ''))
        self.call('invite', guest, 403, role='parent')
        self.call('delete', guest, 403)
        data['entries'].append(dict(at=datetime.now(timezone.utc).isoformat(),kind='wet'))
        self.call('write', guest, log=data, revision=0)
        data['entries'].clear()
        self.call('write', guest, 422, log=data, revision=1)
        full = self.call('read',self.owner)['log']
        self.assertEqual(len(full['entries']), 2)
        self.assertEqual(full['stock'],self.log['stock'])
        with patch('server.time.time',return_value=server.time.time()+43201):
            self.call('read',guest,403)

    def test_parent(self):
        parent = self.join('parent')
        data = self.call('read',parent)['log']
        self.assertEqual(data,self.log)
        data['note'] = 'updated'
        self.call('write',parent,log=data,revision=0)
        self.call('write',self.owner,409,log=self.log,revision=0)
        self.assertEqual(self.call('read',self.owner)['log'],data)
        self.call('revoke',self.owner)
        self.call('read',parent,403)
        self.call('delete',self.owner)
        self.call('read',self.owner,403)
