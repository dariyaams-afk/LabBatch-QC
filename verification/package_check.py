"""Consume the real source ZIP in isolation. No publication or credential access."""
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
from urllib.parse import urlsplit
from zipfile import ZipFile
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
NAME = "dariyaams-afk/qc"
VERSION = "0.3.0"
PACKAGE = f"{NAME}@{VERSION}"
ARCHIVE = ROOT / f"_build/publish/dariyaams-afk-qc-{VERSION}.zip"
EXPECTED = "UV-A T valid=2/3\nmean=1\nrow=7 above_range exact_extrapolation"
MOON = Path(shutil.which("moon") or "moon").resolve()


def run(cwd, env, *args):
    result = subprocess.run([str(MOON), *args], cwd=cwd, env=env, timeout=180,
                            capture_output=True, encoding="utf-8", errors="replace")
    print("$ moon", *args)
    if result.returncode:
        raise RuntimeError(result.stdout + result.stderr)
    return result.stdout.strip()


def inspect_archive():
    with ZipFile(ARCHIVE) as z:
        names = z.namelist()
        assert len(names) == len(set(names))
        assert {"moon.mod", "moon.pkg", "qc.mbt", "numbers.mbt", "LICENSE", "README.md",
                "pkg.generated.mbti", "cmd/main/main.mbt", "examples/import_demo/main.mbt",
                "examples/uv_vis.csv", "examples/parallel_qc.csv", "examples/fluorescence.csv",
                "examples/edge_wls.csv", "weighted.mbt", "validation.mbt", "interval.mbt",
                "critical_values.mbt", "report/json.mbt", "examples/inverse95/main.mbt"} <= set(names)
        for name in names:
            path = ROOT / name
            assert path.resolve().is_relative_to(ROOT) and path.is_file(), name
            assert name.split("/")[0] not in {".git", ".github", "_build", "docs", "tests",
                                              "verification", "web", "scripts", "downstream", ".mooncakes"}, name
            assert not name.startswith(("cmd/web/", "examples/reports/", "examples/public/")), name
            assert name.endswith((".mbt",".mbti",".pkg",".mod",".md",".csv")) or name == "LICENSE", name
            assert z.read(name) == path.read_bytes(), name
        mod = z.read("moon.mod").decode()
        assert f'name = "{NAME}"' in mod and f'version = "{VERSION}"' in mod
        assert 'license = "Apache-2.0"' in mod
        assert hashlib.sha256(z.read("LICENSE")).hexdigest() == (
            "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30")
    blob = ARCHIVE.read_bytes()
    print(f"archive entries={len(names)} bytes={len(blob)} sha256={hashlib.sha256(blob).hexdigest()}")
    return blob


@contextmanager
def local_registry(home, blob, extras=None):
    """Serve the candidate and any verified external ZIPs to a loopback-only client."""
    seen = []
    routes = {}
    for name, (version, data) in {NAME:(VERSION, blob), **(extras or {})}.items():
        metadata = dict(module=name, visibility="PUBLIC", version=version, deps={},
                        checksum=hashlib.sha256(data).hexdigest())
        routes[f"/api/v0/registry/modules/{name}"] = (json.dumps(metadata).encode(), "application/json")
        routes[f"/user/{name}/{version}.zip"] = (data, "application/zip")

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def do_GET(self):
            path = urlsplit(self.path).path
            seen.append(path)
            if path not in routes:
                self.send_error(404)
                return
            payload, content_type = routes[path]
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        addr = f"http://127.0.0.1:{server.server_port}"
        config = {"api": addr, "download": addr, "index": str(home / "no-index")}
        (home / "config.json").write_text(json.dumps(config), encoding="utf-8")
        thread = Thread(target=server.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True)
        thread.start()
        try:
            yield
        finally:
            server.shutdown()
            thread.join()
            print("loopback requests", seen)
        assert all(path in seen for path in routes if path.endswith(".zip"))


def isolated(home):
    env = {k: v for k, v in os.environ.items()
           if not k.startswith(("MOON_", "MOONCAKES_", "MOONBIT_")) or k in ("MOON_CC", "MOON_AR")}
    env.update(MOON_HOME=str(home), MOON_TOOLCHAIN_ROOT=str(MOON.parent.parent),
               MOON_REGISTRY_API="1", MOON_DEP_CACHE="off", GIT_TERMINAL_PROMPT="0")
    return env


def consume(project, env):
    run(project, env, "add", PACKAGE)
    manifest = (project/"moon.mod").read_text(encoding="utf-8")
    assert PACKAGE in manifest
    run(project, env, "check", "--deny-warn")
    output = run(project, env, "run", ".")
    print(output)
    assert output == EXPECTED
    # Compile the two fenced MoonBit fragments of the README verbatim in
    # the consumer, then run the documented example and check the output.
    readme = (project/".mooncakes"/NAME/"README.md").read_text(encoding="utf-8")
    for url in re.findall(r"\]\(([^)\n]+)\)", readme):
        if not url.startswith(("#", "http:", "https:")):
            assert (project/".mooncakes"/NAME/url).is_file(), ("missing installed README link", url)
    snippets = re.findall(r"^~~~moonbit\n(.*?)^~~~", readme, re.MULTILINE | re.DOTALL)
    assert len(snippets) == 2, "update the README example checker"
    (project/"moon.pkg").write_text(snippets[0],encoding="utf-8")
    (project/"main.mbt").write_text(snippets[1], encoding="utf-8")
    run(project, env, "check", "--deny-warn")
    rendered = run(project, env, "run", ".")
    assert rendered.startswith("<!doctype html>") and "<svg" in rendered and "UV-A" in rendered
    assert "排除 · 外推" in rendered and "有效复测不足" in rendered
    print("PASS README library example")
    installed = project/".mooncakes"/NAME
    with ZipFile(ARCHIVE) as z:
        for file in z.namelist():
            assert (installed / file).read_bytes() == z.read(file), file


def main():
    if not __debug__:
        raise SystemExit("Python assertions must be enabled")
    parser = argparse.ArgumentParser()
    parser.add_argument("--public", action="store_true", help="use the public registry after an approved release")
    args = parser.parse_args()
    blob = inspect_archive()
    with TemporaryDirectory(prefix="qc-") as tmp:
        home, project = Path(tmp)/"home", Path(tmp)/"client"
        home.mkdir()
        project.mkdir()
        (project/"moon.mod").write_text('name = "sample/lab"\nversion = "0.1.0"\npreferred_target = "wasm"\n',
                                        encoding="utf-8")
        for file in ("moon.pkg","main.mbt"):
            shutil.copyfile(ROOT/"examples/import_demo"/file, project/file)
        env = isolated(home)
        if args.public:
            print("PUBLIC registry / clean anonymous consumer")
            consume(project, env)
        else:
            env.update(NO_PROXY="127.0.0.1,localhost", no_proxy="127.0.0.1,localhost")
            print("PRE-RELEASE / loopback registry only")
            with local_registry(home, blob):
                consume(project, env)
        print("PASS installed sources match archive and API output")


if __name__ == "__main__":
    main()
