"""Make isolated, deliberately wrong edits and require real failing assertions."""
from pathlib import Path
import argparse
import json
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
    ("lose relative weights in the response moment", "calibration.mbt", "self.sy = self.sy + wy", "self.sy = self.sy + y"),
    ("forget weights in the slope numerator", "calibration.mbt", "self.xy = self.xy + wx * y", "self.xy = self.xy + x * y"),
    ("treat a precision as a frequency", "calibration.mbt", "let nd = mass * d", "let nd = int_of(count) * d"),
    ("allow zero precision", "weighted.mbt", "value.coefficient.compare_int(0) > 0", "value.coefficient.compare_int(0) >= 0"),
    ("let a sample carry a precision", "csv.mbt", 'fields[4].trim() != ""', 'fields[4].trim() == "0"'),
    ("use unweighted pure-error centering", "diagnostics.mbt", "g.sum = g.sum + wz", "g.sum = g.sum + z"),
    ("skip mean-one SSE normalization", "diagnostics.mbt", "ratio_value(total * n, ss_den)", "ratio_value(total * line.mass, ss_den)"),
    ("shift exported weights to the wrong rows", "report/csv.mbt", "w.weights[i - 1]", "w.weights[0]"),
    ("ignore sample precision", "interval.mbt", "weight.value.coefficient * pow10(line.weight_places)", "int_of(1) * pow10(line.weight_places)"),
    ("forget the future reading variance", "interval.mbt", "right * m * v * line.nd", "right * m * v * line.nd * int_of(0)"),
    ("lose the slope uncertainty", "interval.mbt", "left * slope * slope - scale * line.mass * line.mass", "left * slope * slope"),
    ("leak held weights into training", "calibration.mbt", "mass: self.mass - group.mass", "mass: self.mass"),
    ("use the full upper calibration endpoint in a reduced fit", "validation.mbt", "if x == base.hi { second_hi }", "if x == base.hi { base.hi }"),
    ("forget the held concentration in a prediction error", "validation.mbt", "num - x * line.nc.abs()", "num + x * line.nc.abs()"),
    ("round ties away from even", "numbers.mbt", "comparison > 0 ||", "comparison >= 0 ||"),
]


def check(folder, baseline, logs, label):
    p = subprocess.run(["moon", "test"], cwd=folder, capture_output=True, timeout=90,
                       encoding="utf-8", errors="replace")
    text = p.stdout + p.stderr
    if logs is not None:
        (logs/(label+".log")).write_bytes(("$ moon test\nexit "+str(p.returncode)+"\n"+text).encode())
    m = re.search(r"Total tests: (\d+), passed: (\d+), failed: (\d+)", text)
    if not m or int(m[1]) == 0 or (baseline and (p.returncode or int(m[3]))):
        raise RuntimeError("compile/runtime failure cannot count as a detection\n" + text[-900:])
    if not baseline and (p.returncode == 0 or int(m[3]) == 0 or "FAILED:" not in text):
        raise RuntimeError("no failing assertion detected\n" + text[-900:])
    return m[3]


def endpoint_example(folder, logs, injected):
    source=(ROOT/"examples/edge_wls.csv").read_text(encoding="utf-8")
    raw=subprocess.check_output(["moon","run","cmd/main","--","--model","wls","--text",source],
                                cwd=folder,timeout=90,stderr=subprocess.PIPE)
    data=json.loads(raw)
    valid=[row["valid"] for row in data["samples"]]
    expected=[True]*6 if injected else [False,True,True,True,True,False]
    if valid!=expected:
        raise RuntimeError(("unexpected endpoint result",valid,expected))
    label="injected-float-comparison" if injected else "restored-exact-comparison"
    print(label, "eligible",sum(valid),"/ 6",valid)
    if logs is not None:
        (logs/(label+".json")).write_bytes(raw)


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--logs",type=Path,help="new directory to retain all failed assertions and before/after JSON")
    logs=ap.parse_args().logs
    if logs is not None:
        logs.mkdir(parents=True,exist_ok=False)
        (logs/"changes.json").write_bytes((json.dumps(CHANGES,ensure_ascii=False,indent=2)+"\n").encode())
    # Copy only the root module's actual source packages. This also works
    # on an exported review tree with no Git history.
    files = [Path("moon.mod")]
    for folder in (".","report","cmd/main","cmd/web","examples/import_demo","examples/inverse95"):
        files.extend(p.relative_to(ROOT) for p in (ROOT/folder).iterdir()
                     if p.suffix in {".mbt",".pkg"} and p.is_file())
    with tempfile.TemporaryDirectory(prefix="qc-mut-") as tmp:
        folder = Path(tmp)
        for name in files:
            (folder/name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT/name, folder/name)
        check(folder, True,logs,"00-clean")
        for i,(topic, name, before, after) in enumerate(CHANGES,1):
            file = folder/name
            source = file.read_text(encoding="utf-8")
            if source.count(before) != 1:
                raise RuntimeError(f"mutation needs review after source change: {name} {before}")
            try:
                file.write_text(source.replace(before,after),encoding="utf-8")
                count = check(folder, False,logs,f"{i:02d}-injected")
                if topic=="admit a rounded extrapolation":
                    endpoint_example(folder,logs,True)
                print(f"DETECTED: {topic} ({count} failing tests)")
            finally:
                file.write_text(source,encoding="utf-8")
        check(folder, True,logs,"clean-after")
        endpoint_example(folder,logs,False)
    print(f"PASS {len(CHANGES)} selected mutations detected; clean suite passed before and after")


if __name__ == "__main__":
    main()
