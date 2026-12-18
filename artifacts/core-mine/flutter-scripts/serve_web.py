"""Serve the Flutter web build with support for GoRouter's path URLs."""

import gzip
import io
import os
from functools import lru_cache, partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


WEB_ROOT = Path(__file__).resolve().parent.parent / "core_mine" / "build" / "web"

@lru_cache(maxsize=8)
def compressed_file(path, modified_ns, size):
    """Cache compression per build, not per request."""
    return gzip.compress(Path(path).read_bytes(), compresslevel=6)


class FlutterHandler(SimpleHTTPRequestHandler):
    def send_response(self, code, message=None):
        self.response_status = code
        super().send_response(code, message)

    def send_head(self):
        request_path = urlsplit(self.path).path
        target = Path(self.translate_path(request_path))
        # Only page routes fall back to index.html; missing assets stay 404s.
        if not target.exists() and not Path(request_path).suffix:
            self.path = "/index.html"
            target = Path(self.translate_path("/index.html"))
        if (
            target.is_file()
            and target.suffix in {".js", ".css", ".json", ".wasm", ".svg"}
            and "gzip" in self.headers.get("Accept-Encoding", "")
            and not self.headers.get("Range")
        ):
            stat = target.stat()
            etag = f'"{stat.st_mtime_ns:x}-{stat.st_size:x}-gzip"'
            if self.headers.get("If-None-Match") == etag:
                self.send_response(304)
                self.send_header("ETag", etag)
                self.send_header("Vary", "Accept-Encoding")
                self.end_headers()
                return None
            content = compressed_file(str(target), stat.st_mtime_ns, stat.st_size)
            self.send_response(200)
            self.send_header("Content-Type", self.guess_type(str(target)))
            self.send_header("Content-Encoding", "gzip")
            self.send_header("Content-Length", str(len(content)))
            self.send_header("ETag", etag)
            self.send_header("Last-Modified", self.date_time_string(stat.st_mtime))
            self.send_header("Vary", "Accept-Encoding")
            self.end_headers()
            return io.BytesIO(content)
        return super().send_head()

    def end_headers(self):
        suffix = Path(urlsplit(self.path).path).suffix.lower()
        if getattr(self, "response_status", 200) >= 400:
            cache_control = "no-store"
        elif suffix in {".png", ".jpg", ".jpeg", ".webp", ".gif",
                        ".svg", ".ttf", ".woff", ".woff2", ".wasm"}:
            cache_control = "public, max-age=3600"
        else:
            # Revalidate code and HTML so rebuilding never serves old code.
            cache_control = "no-cache"
        self.send_header("Cache-Control", cache_control)
        super().end_headers()


if __name__ == "__main__":
    if not (WEB_ROOT / "index.html").is_file():
        raise SystemExit("Missing web build. Run flutter build web in core_mine first.")
    port = int(os.environ.get("PORT", "5000"))
    server = ThreadingHTTPServer(
        ("0.0.0.0", port), partial(FlutterHandler, directory=str(WEB_ROOT))
    )
    print(f"Core Mine web preview listening on port {port}", flush=True)
    server.serve_forever()
