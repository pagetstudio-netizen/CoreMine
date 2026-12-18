"""Smoke tests for routing, compression and safe browser caching."""
import gzip
import http.client
import tempfile
import threading
import unittest
from functools import partial
from http.server import ThreadingHTTPServer
from pathlib import Path

from serve_web import FlutterHandler


class WebServerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = tempfile.TemporaryDirectory()
        root = Path(cls.directory.name)
        (root / "index.html").write_text("<html>CoreMine</html>")
        cls.bundle = b"var coreMine = 'support';\n" * 500
        (root / "main.dart.js").write_bytes(cls.bundle)
        (root / "icon.png").write_bytes(b"image")
        cls.server = ThreadingHTTPServer(
            ("127.0.0.1", 0),
            partial(FlutterHandler, directory=cls.directory.name),
        )
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()
        cls.thread.join()
        cls.directory.cleanup()

    def request(self, path, headers=None):
        connection = http.client.HTTPConnection(*self.server.server_address)
        connection.request("GET", path, headers=headers or {})
        response = connection.getresponse()
        result = response.status, dict(response.getheaders()), response.read()
        connection.close()
        return result

    def test_code_is_compressed_and_revalidated(self):
        status, headers, body = self.request(
            "/main.dart.js", {"Accept-Encoding": "gzip"}
        )
        self.assertEqual(status, 200)
        self.assertEqual(headers["Content-Encoding"], "gzip")
        self.assertEqual(gzip.decompress(body), self.bundle)
        self.assertLess(len(body), len(self.bundle))
        self.assertEqual(headers["Cache-Control"], "no-cache")
        status, _, body = self.request(
            "/main.dart.js",
            {"Accept-Encoding": "gzip", "If-None-Match": headers["ETag"]},
        )
        self.assertEqual(status, 304)
        self.assertEqual(body, b"")

    def test_public_routes_and_assets(self):
        status, headers, body = self.request("/register")
        self.assertEqual(status, 200)
        self.assertIn(b"CoreMine", body)
        self.assertEqual(headers["Cache-Control"], "no-cache")
        status, headers, _ = self.request("/icon.png")
        self.assertEqual(status, 200)
        self.assertEqual(headers["Cache-Control"], "public, max-age=3600")

    def test_missing_assets_remain_uncached_404(self):
        status, headers, _ = self.request("/missing.js")
        self.assertEqual(status, 404)
        self.assertEqual(headers["Cache-Control"], "no-store")


if __name__ == "__main__":
    unittest.main()
