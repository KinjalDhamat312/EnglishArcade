"""Serves build/web at http://localhost:8080, always giving the browser the latest build."""
import functools
import http.server

# Replaces the caching worker that earlier builds installed: empties its cache, removes it, reloads.
REMOVE_WORKER = b"""
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil((async () => {
  for (const key of await caches.keys()) await caches.delete(key);
  await self.registration.unregister();
  for (const client of await self.clients.matchAll({type: 'window'})) client.navigate(client.url);
})()));
"""


class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path.split("?")[0] != "/flutter_service_worker.js":
            return super().do_GET()
        self.send_response(200)
        self.send_header("Content-Type", "text/javascript")
        self.send_header("Content-Length", str(len(REMOVE_WORKER)))
        self.end_headers()
        self.wfile.write(REMOVE_WORKER)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        if self.path.split("?")[0] in ("/", "/index.html"):
            # Drops old cached files only; saved progress is kept.
            self.send_header("Clear-Site-Data", '"cache"')
        super().end_headers()


handler = functools.partial(Handler, directory="build/web")
http.server.ThreadingHTTPServer(("127.0.0.1", 8080), handler).serve_forever()
