"""Exercise the same helper process used by Emacs."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urljoin
from urllib.request import build_opener, ProxyHandler


class PreviewTest(unittest.TestCase):
    def test_export_only(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            script = Path(__file__).resolve().parents[1] / "scripts/preview.py"
            page = root / "test note.html"
            page.write_text('<img src="bell.svg">')
            sidecar = root / "test note_files/libs"
            sidecar.mkdir(parents=True)
            (sidecar / "app.js").write_text("js")
            image = root / "assets/typst-render/test note"
            image.mkdir(parents=True)
            (image / "figure.svg").write_text("svg")
            (root / "bell.svg").write_text("bell")
            (root / "unrelated.svg").write_text("private")
            (root / "notes.org").write_text("private")
            (sidecar / "link.js").symlink_to(root / "notes.org")
            with subprocess.Popen([sys.executable, "-I", script, page],
                                  stdout=subprocess.PIPE, text=True) as service:
                try:
                    url = service.stdout.readline().strip()
                    self.assertTrue(url.startswith("http://127.0.0.1:"))
                    client = build_opener(ProxyHandler({}))
                    for relative, body in [("", page.read_bytes()), ("bell.svg", b"bell"),
                                           ("test%20note_files/libs/app.js", b"js"),
                                           ("assets/typst-render/test%20note/figure.svg", b"svg")]:
                        with client.open(urljoin(url, relative), timeout=3) as response:
                            self.assertEqual(response.read(), body)
                            self.assertEqual(response.headers["Referrer-Policy"], "no-referrer")
                    for relative in ("./", "/test%20note.html", "notes.org", "unrelated.svg",
                                     "test%20note_files/libs/", "test%20note_files/libs/link.js",
                                     "test%20note_files/%2e%2e/notes.org"):
                        with self.assertRaises(HTTPError) as request:
                            client.open(urljoin(url, relative), timeout=3)
                        self.assertEqual(request.exception.code, 404)
                finally:
                    service.terminate()


if __name__ == "__main__":
    unittest.main()
