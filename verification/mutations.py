"""Make isolated, deliberately wrong edits and require real failing assertions."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CHANGES = [
    ("lose the lower endpoint", "trace.mbt", "numerator >= lower &&", "numerator > lower &&"),
    ("admit a rounded extrapolation", "trace.mbt",
     "let inside = numerator >= lower && numerator <= upper",
     "let inside = raw >= line.fit.min_x && raw <= line.fit.max_x"),
    ("ignore the slope sign", "trace.mbt", "line.nc.compare_int(0) < 0", "line.nc.compare_int(0) > 0"),
    ("use population SD", "replicates.mbt", "let df = int_of(n - 1)", "let df = int_of(n)"),
    ("fail an equal threshold", "replicates.mbt", "pow10(2 * limit.places) >", "pow10(2 * limit.places) >="),
    ("aggregate rejected rows", "qc.mbt", "group.add(num, sample.valid)", "group.add(num, true)"),
    ("drop rejected rows", "qc.mbt", "samples.push(sample)", "if sample.valid { samples.push(sample) }"),
    ("reverse a residual", "calibration.mbt", "quotient(difference, line.response_den)",
     "quotient(-difference, line.response_den)"),
    ("incorrect pure-error df", "diagnostics.mbt", "line.fit.n - levels", "line.fit.n - 1"),
    ("round ties away from even", "numbers.mbt", "comparison > 0 ||", "comparison >= 0 ||"),
]


def check(folder, baseline):
    p = subprocess.run(["moon", "test"], cwd=folder, capture_output=True, timeout=90,
                       encoding="utf-8", errors="replace")
    text = p.stdout + p.stderr
    m = re.search(r"Total tests: (\d+), passed: (\d+), failed: (\d+)", text)
    if not m or int(m[1]) == 0 or (baseline and (p.returncode or int(m[3]))):
        raise RuntimeError("compile/runtime failure cannot count as a detection\n" + text[-900:])
    if not baseline and (p.returncode == 0 or int(m[3]) == 0 or "FAILED:" not in text):
        raise RuntimeError("no failing assertion detected\n" + text[-900:])
    return m[3]


def main():
    files = subprocess.check_output(["git", "ls-files", "-z", "--", "*.mbt", "*.pkg", "moon.mod"],
                                    cwd=ROOT).decode().split("\0")
    with tempfile.TemporaryDirectory(prefix="qc-mut-") as tmp:
        folder = Path(tmp)
        for name in filter(None, files):
            (folder/name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT/name, folder/name)
        check(folder, True)
        for topic, name, before, after in CHANGES:
            file = folder/name
            source = file.read_text(encoding="utf-8")
            if source.count(before) != 1:
                raise RuntimeError(f"mutation needs review after source change: {name} {before}")
            try:
                file.write_text(source.replace(before,after),encoding="utf-8")
                count = check(folder, False)
                print(f"DETECTED: {topic} ({count} failing tests)")
            finally:
                file.write_text(source,encoding="utf-8")
        check(folder, True)
    print(f"PASS {len(CHANGES)} selected mutations detected; clean suite passed before and after")


if __name__ == "__main__":
    main()
