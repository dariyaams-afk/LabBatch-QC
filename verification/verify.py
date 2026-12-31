"""Exercise the actual compiled CLI, not a Python port of the production code."""
import argparse
import json
from pathlib import Path
import random
import subprocess
from tempfile import TemporaryDirectory

from independent import Check
from public_data import HEADER, norris_text, dai_text

ROOT = Path(__file__).resolve().parents[1]
SEED = 20261230
CASES = [
    ("examples/known_line.csv", 5, 3),
    ("examples/negative_slope.csv", 10, 2),
    ("examples/uv_vis.csv", 5, 3),
    ("examples/fluorescence.csv", 5, 3),
    ("examples/parallel_qc.csv", 5, 3),
    ("examples/public/pb570.csv", 10, 2),
    ("tests/regression/decimal_endpoints.csv", 10, 2),
]


def command(target, release, package="cmd/main"):
    suffix = {"js": ".js", "native": ".exe"}.get(target, ".wasm")
    folder = ROOT / "_build" / target / ("release" if release else "debug") / "build" / package
    path = folder / (Path(package).name + suffix)
    if target == "native" and not path.is_file():
        path = folder / Path(package).name
    if not path.is_file():
        raise FileNotFoundError(f"build the CLI first with moon build --target {target}"
                                + (" --release" if release else ""))
    if target == "native":
        return [str(path)]
    if target == "js":
        return ["node", str(path)]
    return ["moonrun", str(path), "--"]


def invoke(cmd, *args, code=0, stdin=None):
    r = subprocess.run([*cmd, *map(str, args)], cwd=ROOT, input=stdin, capture_output=True, timeout=45)
    stdout = r.stdout.decode("utf-8")
    stderr = r.stderr.decode("utf-8", errors="replace")
    if r.returncode != code:
        raise AssertionError((cmd, args[:2], code, r.returncode, stdout[:260], stderr[-500:]))
    return stdout


def parse_result(content):
    def reject(value):
        raise ValueError(value)
    result = json.loads(content, parse_constant=reject)
    # Re-encoding with allow_nan=False also catches overflow such as 1e9999.
    json.dumps(result, allow_nan=False)
    assert result["schema_version"] == ("0.3.0" if "weighting" in result["trace"] else "0.2.0")
    assert len(result["trace"]["records"]) == len(result["standards"]) + len(result["samples"])
    return result


def random_case(rng, case):
    # Integer decimal strings fix the inputs independently of host float formatting.
    direction = -1 if case % 2 else 1
    slope = direction * rng.randint(8, 300)
    intercept = rng.randint(-500, 500)
    size = rng.randint(3, 9)
    exponent = rng.choice([-70, -19, -4, -1, 0, 8, 32, 80])
    x_exp = rng.choice([-22, -3, 0, 13, 40])
    rows = []
    for i in range(size):
        for j in range(1 + rng.randrange(3)):
            response = intercept + slope*i + rng.randint(-3, 3)
            rows.append(f"standard,S{i}-{j},{i}e{x_exp},{response}e{exponent}")
    for i in range(14):
        response = intercept*10 + slope*rng.randint(-4, size*10+3)
        rows.append(f"sample,ID{i%4},,{response}e{exponent-1}")
    rng.shuffle(rows)
    return HEADER + "\n".join(rows)


def smoke(cmd, target):
    example = (ROOT / "examples/known_line.csv").read_text(encoding="utf-8")
    assert parse_result(invoke(cmd))["quality"][0]["n_valid"] == 2
    assert "LabBatch-QC 0.3.0" in invoke(cmd, "--version")
    assert "--file" in invoke(cmd, "--help")
    expected = parse_result(invoke(cmd, example, "5", "3"))
    assert expected == parse_result(invoke(cmd, "--text", example, "--rsd", "5", "--min-replicates", "3"))
    cases = [
        ["--text", "bad"], ["--text", ""], ["--rsd", "5"], ["--text", example, "--rsd", "NaN"],
        ["--text", example, "--rsd", "1e-400"], ["--file"], ["--text", example, "--min-replicates", "1"],
        ["--file", "one", "--file", "two"], ["--text", example, "--bad", "1"],
    ]
    for args in cases:
        assert "ERROR:" in invoke(cmd, *args, code=2)
    if target == "wasm-gc":
        assert "Wasm GC" in invoke(cmd, "--file", "examples/known_line.csv", code=2)
        return
    with TemporaryDirectory() as tmp:
        p = Path(tmp) / "QC α 样品,1.csv"
        new = Path(tmp) / "report output.json"
        data = ("\ufeff" + example.replace("\n", "\r\n")).encode("utf-8")
        p.write_bytes(data)
        result = parse_result(invoke(cmd, "--file", p, "5", "3"))
        assert expected == result
        assert expected == parse_result(invoke(cmd, "--file", "-", "5", "3", stdin=data))
        invoke(cmd, "--file", p, "--out", new, "5", "3")
        assert parse_result(new.read_text(encoding="utf-8")) == expected
        assert "cannot create" in invoke(cmd, "--file", p, "--out", p, code=2)
        assert p.read_bytes() == data
        assert "cannot read" in invoke(cmd, "--file", p.parent / "missing.csv", code=2)
        p.write_bytes(HEADER.encode() + b"sample,\xff,,1\n")
        assert "row 2: invalid UTF-8" in invoke(cmd, "--file", p, code=2)
        p.write_text(HEADER + 'sample,"unclosed,,1', encoding="utf-8")
        assert "row 2: unterminated" in invoke(cmd, "--file", p, code=2)


def verify(cmd, target, cases, norris, dai):
    check = Check()
    count = 0

    def trial(text, limit, minimum, label, path=None):
        nonlocal count
        args = ["--file", path] if path and target != "wasm-gc" else ["--text", text]
        batch = parse_result(invoke(cmd, *args, "--rsd", limit, "--min-replicates", minimum, "--curve-id", label))
        assert batch["trace"]["curve_id"] == label
        assert all(dec["curve_id"] == label for dec in batch["trace"]["decisions"])
        for record in batch["trace"]["records"]:
            first = record["observation"]["row"]
            assert record["raw_record"] == "\n".join(text.splitlines()[first-1:record["end_row"]])
        check.verify(text, batch, limit, minimum, label)
        count += 1
        return batch

    for file, limit, minimum in CASES:
        path = ROOT / file
        text = path.read_text(encoding="utf-8")
        batch = trial(text, limit, minimum, path.stem, file)
        f = batch["fit"]
        print(f"{file} n={f['n']} slope={f['slope']} intercept={f['intercept']} R2={f['r2']}")
        if file.endswith("decimal_endpoints.csv"):
            assert [r["valid"] for r in batch["samples"]] == [True, True, False, False]
            assert batch["quality"][0]["n_valid"] == 2
            old = json.loads((ROOT/"tests/regression/baseline_0a27564.json").read_bytes())
            assert old["quality"][0]["n_valid"] == 1 and old["samples"][0]["flag"] == "out_of_range"
    source = (ROOT/"examples/public/pb570.csv").read_text(encoding="utf-8")
    if dai:
        assert dai_text(dai) == source
        print("Dai source DOCX SHA-256 and six table rows MATCH")
    standards = source.splitlines()[1:]
    observed = []
    for i, row in enumerate(standards):
        _, _, concentration, response = row.split(",")
        text = HEADER + "\n".join(standards[:i] + standards[i+1:] + ["sample,holdout,," + response])
        b = trial(text, 10, 2, "leave" + str(i))
        decision = b["trace"]["decisions"][0]
        assert (decision.get("used") is not None) == (0 < i < len(standards)-1)
        measured = decision["estimate"]
        if decision.get("used") is not None:
            observed.append(abs(measured - float(concentration)))
        print(f"Dai holdout x={concentration} estimate={measured:.12g} {decision['position']}")
    print(f"Dai interior held-out standards n=4 MAE={sum(observed)/len(observed):.12g} mg/L")
    if norris:
        b = trial(norris_text(norris), 10, 2, "NIST-Norris")
        d = {**b["fit"], **b["trace"]["diagnostics"]}
        for key, ref in dict(intercept=-0.262323073774029, slope=1.00211681802045,
                             r2=0.999993745883712, sse=26.6173985294224, residual_sd=0.884796396144373).items():
            error = abs(d[key]-ref)
            assert error <= 1e-14*abs(ref), (key, error)
            print(f"Norris {key}: observed={d[key]:.17g} NIST={ref:.15g} abs.error={error:.3g} rtol=1e-14")
    rng = random.Random(SEED)
    for i in range(cases):
        trial(random_case(rng, i), rng.choice((0, 5, 10, 30, 100)), rng.randrange(2, 6), f"seed{SEED}-{i}")
    print(f"PASS {target} batches={count}, numerical checks={check.n}, random={cases}, "
          f"max error={check.max_ulp:.3g} ULP, max abs={check.max_abs:.3g}, tolerance=1 ULP")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--target", choices=["native","wasm","wasm-gc","js"], default="wasm")
    parser.add_argument("--release", action="store_true")
    parser.add_argument("--cases", type=int, default=16)
    parser.add_argument("--norris", type=Path, help="Optional unmodified Norris.dat")
    parser.add_argument("--dai", type=Path, help="Optional original Dai DOCX")
    args = parser.parse_args()
    if not __debug__:
        raise SystemExit("Python assertions must be enabled")
    cmd = command(args.target, args.release)
    smoke(cmd, args.target)
    print(f"CLI contract PASS target={args.target} release={args.release}")
    verify(cmd, args.target, args.cases, args.norris, args.dai)


if __name__ == "__main__":
    main()
