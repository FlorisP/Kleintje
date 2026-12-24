import http.client
import json
import os
import tempfile
import threading
import unittest
import server
from tailscale_server import PrivateAPI

class PrivateService(unittest.TestCase):
    def test_parent_sessions(self):
        with tempfile.TemporaryDirectory() as path:
            server.DB = os.path.join(path,'test.sqlite')
            server.setup()
            with server.ThreadingHTTPServer(('127.0.0.1',0),PrivateAPI) as httpd:
                thread=threading.Thread(target=httpd.serve_forever,daemon=True)
                thread.start()
                def post(route,key='',**body):
                    conn=http.client.HTTPConnection(*httpd.server_address,timeout=4)
                    conn.request('POST','/api/'+route,json.dumps(body),
                                 {'Content-Type':'application/json','Authorization':'Bearer '+key})
                    response=conn.getresponse()
                    self.assertEqual(response.status,200)
                    return json.loads(response.read())
                try:
                    self.assertEqual(post('status')['service'],'reintje')
                    owner=post('create',log={'note':'1'})['key']
                    code=post('invite',owner,role='parent')['code']
                    parent=post('join',code)['key']
                    post('write',owner,log={'note':'2'},revision=0)
                    self.assertEqual(post('read',parent)['log']['note'],'2')
                finally:
                    httpd.shutdown()
                    thread.join()
