"""Private Kleintje API for Tailscale Serve. Bind only to loopback."""
import server

class PrivateAPI(server.Handler):
    def do_GET(self):
        self.send_error(405)
    do_HEAD = do_GET

if __name__ == '__main__':
    server.setup()
    with server.ThreadingHTTPServer(('127.0.0.1', 39572), PrivateAPI) as httpd:
        print('Kleintje luistert lokaal. Laat dit proces draaien.', flush=True)
        httpd.serve_forever()
