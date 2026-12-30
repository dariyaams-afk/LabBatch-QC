"""The same release checks run in GitHub Actions and an independent checkout."""
import argparse
import hashlib
import os
from pathlib import Path
import platform
import re
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
TARGETS = ("wasm", "wasm-gc", "js", "native")
ENV = {**os.environ, "NO_COLOR": "1", "PYTHONUTF8": "1"}


def run(*cmd, show=True):
    display = " ".join("python" if part == sys.executable else str(part) for part in cmd)
    print("$", display, flush=True)
    r = subprocess.run(cmd, cwd=ROOT, env=ENV, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       encoding="utf-8", errors="replace", timeout=600)
    clean = r.stdout.replace(str(ROOT), "<repo>")
    if show or r.returncode:
        print(clean.rstrip(), flush=True)
    if r.returncode:
        raise SystemExit(f"FAIL exit {r.returncode} at {display}")
    return r.stdout


def compiler_ok(text):
    version = re.search(r"\bmoonc v?(\d+)\.(\d+)\.(\d+)(?:-([^\s+]+))?", text)
    if not version:
        return False
    triple = tuple(map(int, version.groups()[:3]))
    pre = version[4]
    if triple != (1, 0, 0):
        return triple > (1, 0, 0)
    if pre is None:
        return True
    rc = re.fullmatch(r"rc\.?(\d+)", pre)
    return rc is not None and int(rc[1]) >= 3


def require_clean():
    run("git", "diff", "--exit-code")
    if run("git", "status", "--porcelain"):
        raise SystemExit("checkout has uncommitted files")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--cases", type=int, default=16)
    parser.add_argument("--clean", action="store_true", help="require an untouched clean checkout")
    parser.add_argument("--dai", type=Path)
    parser.add_argument("--norris", type=Path)
    args = parser.parse_args()
    if not __debug__ or args.cases < 1:
        raise SystemExit("Use Python without -O and request at least one generated case")
    started = time.monotonic()
    sha = run("git", "rev-parse", "HEAD").strip()
    print(platform.platform(), platform.machine(), "Python", platform.python_version())
    if args.clean:
        require_clean()
    run("node", "--version")
    if not compiler_ok(run("moon", "version", "--all")):
        raise SystemExit("requires moonc >= 1.0.0-rc3")
    run("moon", "check", "--deny-warn")
    run("moon", "check", "--target", "all", "--deny-warn")
    run("moon", "build")
    run("moon", "fmt", "--check")
    run(sys.executable, "verification/docs_check.py")
    if args.clean:
        run("moon", "fmt")
        run("moon", "info")
        require_clean()
    summary = []
    for release in (False, True):
        mode = ["--release"] if release else []
        run("moon", "build", "--target", "all", *mode)
        for target in TARGETS:
            suffix = [] if target == "wasm" and not release else ["--target", target]
            log = run("moon", "test", *suffix, *mode)
            matches = re.findall(r"Total tests: (\d+), passed: (\d+), failed: (\d+)", log)
            if not matches or any(int(a) == 0 or a != b or c != "0" for a, b, c in matches):
                raise SystemExit("missing or failing MoonBit test summary")
            args_extra = []
            if args.dai:
                args_extra.extend(["--dai", str(args.dai.resolve())])
            if args.norris:
                args_extra.extend(["--norris", str(args.norris.resolve())])
            script = run(sys.executable, "verification/verify.py", "--target", target,
                         "--cases", str(args.cases), *mode, *args_extra)
            summary.append((target, "release" if release else "debug", matches[-1], script.splitlines()[-1]))
    run(sys.executable, "verification/examples.py")
    run(sys.executable, "verification/mutations.py")
    run("moon", "run", "examples/import_demo")
    run("moon", "run", "cmd/main", "--", "--file", "examples/uv_vis.csv",
        "--rsd", "5", "--min-replicates", "3")
    archive = ROOT / "_build/publish/dariyaams-afk-qc-0.2.0.zip"
    run("moon", "package", "--list")
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    run("moon", "package")
    if digest != hashlib.sha256(archive.read_bytes()).hexdigest():
        raise SystemExit("successive archive digests differ")
    run(sys.executable, "verification/package_check.py")
    if args.clean:
        require_clean()
    lines = [f"## LabBatch-QC verification at {sha}", "",
             "| Target | Mode | Tests | Passed | Failed | Reference |",
             "|---|---|---:|---:|---:|---|"]
    for target, mode, (n, passed, failed), reference in summary:
        lines.append(f"| {target} | {mode} | {n} | {passed} | {failed} | {reference} |")
    lines.extend(["", f"Repeated ZIP SHA-256 {digest}", "",
                  "Isolated loopback installation passed. No public release performed.",
                  f"Elapsed {time.monotonic()-started:.1f} s"])
    report = "\n".join(lines) + "\n"
    print(report, flush=True)
    if os.getenv("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as file:
            file.write(report)


if __name__ == "__main__":
    main()
