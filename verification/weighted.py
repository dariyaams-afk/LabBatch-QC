"""Independent differential and metamorphic checks against compiled batch entry points."""
import argparse
import random
from independent import Check
from verify import ROOT, command, invoke, parse_result, random_case

SEED = 0x574C53
HEAD = "kind,id,concentration,response,weight\n"
BASE = "standard,A,0,1,1\nstandard,B,1,4,2\nstandard,C,2,5,1\n"
NEAR = "".join("sample,T,,"+s+",\n" for s in (
    "1.49999999999999999999999999999","1.5","1.50000000000000000000000000001",
    "5.49999999999999999999999999999","5.5","5.50000000000000000000000000001"))
FIXED = {
    "rising": BASE+NEAR,
    "falling": "standard,A,0,5,1\nstandard,B,1,4,2\nstandard,C,2,1,1\n"+NEAR,
    "weight_digits": BASE.replace("4,2", "4,2.00000000000000000000000001")+NEAR,
    "identical_double_levels": "standard,A,1,1,1\nstandard,B,1.000000000000000001,1.1,2\n"
                               "standard,C,2,5,1\nsample,T,,1,\nsample,T,,3,",
    "spanning": "standard,A,0,1e-100,1e400\nstandard,B,1e100,3e-100,1e-400\n"
                "standard,C,2e100,5e-100,1e-399\nsample,T,,5.0000000000000001e-100,\nsample,T,,5e-100,",
    "opposing": "standard,L,0,1e200,1e-50\nstandard,M,1e100,1e199,3\n"
                "standard,H,2e100,-1e200,1e-50\nsample,T,,-1e199,",
    "repeat": "standard,A,0,0,0.1\nstandard,B,0,2,0.3\nstandard,C,1,3.5,0.2\nstandard,D,2,6.5,0.4\n"
              "sample,S,,4,\nsample,S,,6.4,\nsample,S,,7,",
}


def reject(cmd):
    def fail(text, message, *options):
        result = invoke(cmd, "--text", text, *options, code=2)
        assert message in result and result.startswith("ERROR:") and "schema_version" not in result, result[:200]

    fail(HEAD+BASE, "four fields")
    fail(HEAD+BASE, "unknown", "--model", "auto")
    fail(HEAD+BASE, "repeated", "--model", "wls", "--model", "ols")
    fail(HEAD+BASE+"sample,X,,3,1", "row 5: sample weight", "--model", "wls")
    for value in ("-0","-0.1","0e23","", "1e401","NaN","Inf","." , "1"*97):
        fail(HEAD+BASE.replace("4,2","4,"+value), "row 3", "--model", "wls")
    print("PASS invalid/repeated models, implicit weight column, sample weight and 9 invalid weight fields")


def verify(cmd, cases):
    check = Check()
    rng = random.Random(SEED)
    trials = 0

    def trial(text, label, limit=5, count=3, weighted=True):
        nonlocal trials
        args = ["--model", "wls" if weighted else "ols", "--curve-id", label, "--rsd", limit,
                "--min-replicates", count]
        batch = parse_result(invoke(cmd, "--text", text, *args))
        assert ("weighting" in batch["trace"]) == weighted
        assert all(d["curve_id"] == label for d in batch["trace"]["decisions"])
        assert [r["raw_record"] for r in batch["trace"]["records"]] == text.splitlines()[1:]
        check.verify(text, batch, limit, count, label)
        trials += 1
        return batch

    for label, body in FIXED.items():
        trial(HEAD+body, label)
    for index in (1,2):
        text = (ROOT / f"examples/public/hg/hg_s{index}_wls.csv").read_text(encoding="utf-8")
        b = trial(text, f"Hg-S{index}")
        print(f"real S{index} WLS", b["fit"], b["quality"][0], b["quality"][-1])
    transforms = 0
    for case in range(cases):
        source = random_case(rng, case)
        rows = source.splitlines()[1:]
        varied = [f"{rng.randrange(1,10**12)}e{rng.randint(-42,42)}" if r.startswith("standard,") else ""
                  for r in rows]

        def make(weights):
            return HEAD + "\n".join(r+","+weight for r, weight in zip(rows, weights, strict=True))

        name = f"wls-{SEED}-{case}"
        limit = rng.choice((0,1.5,5,10,50))
        count = rng.randint(2,5)
        actual = trial(make(varied), name, limit, count)
        # Re-run selected draws under equivalent representations. These
        # transformations are not counted as additional independent draws.
        if case % 8 == 0:
            scaled = [w.split("e")[0]+"e"+str(int(w.split("e")[1])+200) if w else "" for w in varied]
            second = trial(make(scaled), name, limit, count)
            for key in ("fit", "samples", "standards", "quality"):
                assert second[key] == actual[key], (name, key)
            for key in ("decisions", "diagnostics"):
                assert second["trace"][key] == actual["trace"][key]
            baseline = trial(source, name, limit, count, False)
            ones = trial(make(["1" if w else "" for w in varied]), name, limit, count)
            for key in ("fit", "samples", "standards", "quality"):
                assert baseline[key] == ones[key]
            for key in ("decisions", "diagnostics"):
                assert baseline["trace"][key] == ones["trace"][key]
            reverse = trial(HEAD+"\n".join(reversed(make(varied).splitlines()[1:])), name, limit, count)
            assert reverse["fit"] == actual["fit"]
            assert reverse["trace"]["diagnostics"] == actual["trace"]["diagnostics"]
            groups = lambda b: sorted(b["quality"], key=lambda g: g["sample_id"])
            assert groups(reverse) == groups(actual)
            transforms += 4
    reject(cmd)
    print(f"PASS WLS draws={cases}, seed={SEED}, fixed={len(FIXED)}, published batches=2, "
          f"transform runs={transforms}, CLI batches={trials}, numeric checks={check.n}, "
          f"max error={check.max_ulp:.3g} ULP, max abs={check.max_abs:.3g}, tolerance=1 ULP")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--target", choices=("wasm","wasm-gc","native","js"), default="wasm")
    ap.add_argument("--release", action="store_true")
    ap.add_argument("--cases", type=int, default=32)
    args = ap.parse_args()
    if not __debug__ or args.cases < 1:
        raise SystemExit("positive case count and Python assertions required")
    verify(command(args.target, args.release), args.cases)
