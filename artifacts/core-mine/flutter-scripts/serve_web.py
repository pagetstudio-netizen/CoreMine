"""Serve the Flutter web build with support for GoRouter's path URLs."""

import os
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import unquote, urlsplit


WEB_ROOT = Path(__file__).resolve().parent.parent / "core_mine" / "build" / "web"


class FlutterHandler(SimpleHTTPRequestHandler):
    def translate_path(self, path):
        root = WEB_ROOT.resolve()
        target = Path(super().translate_path(path)).resolve()
        try:
            target.relative_to(root)
        except ValueError:
            return str(root / "__path_outside_web_root__")
        return str(target)

    def send_response(self, code, message=None):
        self.response_status = code
        super().send_response(code, message)

    def send_head(self):
        request_path = urlsplit(self.path).path
        decoded_path = unquote(request_path)
        if any(
            segment == ".."
            for segment in decoded_path.replace("\\", "/").split("/")
        ):
            self.send_error(403)
            return None
        target = Path(self.translate_path(request_path))
        # Only page routes fall back to index.html; missing assets stay 404s.
        if not target.exists() and not Path(request_path).suffix:
            self.path = "/index.html"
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
