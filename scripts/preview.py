"""Serve one trusted Quarto export and its display files on loopback."""
import os
import secrets
import sys
import time
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import quote, unquote, urlsplit


class Figures(HTMLParser):
    """Only share adjacent images referenced by this page."""
    def __init__(self):
        super().__init__()
        self.names = set()

    def handle_starttag(self, tag, attrs):
        if tag == "img" and (src := dict(attrs).get("src")):
            name = unquote(urlsplit(src).path).removeprefix("./")
            if Path(name).suffix.lower() in (".svg", ".png", ".jpg", ".jpeg", ".webp", ".gif"):
                self.names.add(name)


class Preview(SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass  # The request path contains the preview token.

    def end_headers(self):
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def send_head(self):
        path = unquote(urlsplit(self.path).path)
        if not path.startswith(self.server.prefix):
            return self.send_error(404)
        name = path[len(self.server.prefix):]
        if any(not p or p.startswith(".") for p in name.split("/")):
            return self.send_error(404)
        page = self.server.page
        target = page.parent / name
        # Quarto libraries, Typst output, and adjacent figures only.
        if target != page and not (
            name.startswith(page.stem + "_files/")
            or name.startswith("assets/typst-render/" + page.stem + "/")
            or name in self.server.figures
        ):
            return self.send_error(404)
        if target.resolve() != target or not target.is_file():
            return self.send_error(404)
        # Serve exactly the file that passed the checks, with no directory indexes.
        response = target.open("rb")
        self.send_response(200)
        self.send_header("Content-Type", self.guess_type(str(target)))
        self.send_header("Content-Length", str(os.fstat(response.fileno()).st_size))
        self.end_headers()
        return response


def main(page):
    parent = os.getppid()
    deadline = time.monotonic() + 900
    with ThreadingHTTPServer(("127.0.0.1", 0), Preview) as server:
        server.page = page.parent.resolve(strict=True) / page.name
        if server.page.is_symlink() or not server.page.is_file():
            raise ValueError("Select a regular HTML file")
        figures = Figures()
        figures.feed(server.page.read_text(encoding="utf-8", errors="replace"))
        server.figures = figures.names
        server.prefix = f"/{secrets.token_urlsafe(24)}/"
        server.timeout = 1
        print(f"http://127.0.0.1:{server.server_port}{server.prefix}{quote(page.name)}",
              flush=True)
        while time.monotonic() < deadline and os.getppid() == parent:
            server.handle_request()


if __name__ == "__main__":
    main(Path(sys.argv[1]))
