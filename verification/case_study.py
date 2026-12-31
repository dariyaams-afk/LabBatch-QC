"""Replay the two published UV–Vis batches and leave out whole standard levels."""
import argparse
from fractions import Fraction as Q
import hashlib
import json
from math import sqrt
from pathlib import Path
from tempfile import TemporaryDirectory

from examples import hg_batch, validate_html, validate_csv
from hg_source import DIR, SNAPSHOT, SNAPSHOT_HASH, datasets
from independent import Check
from levels import compare as check_folds
from verify import ROOT, command, invoke, parse_result


def cross_validate(text, cmd, weighted, check):
    # No unknown sample, nor any reading from the held-out target level,
    # participates in a fold's fit. The fixed WLS input weights are external
    # to this batch. Neither the folds nor the two batches are independent studies.
    header, *rows = text.splitlines()
    standards = [r for r in rows if r.startswith("standard,")]
    folds = []
    errors = []
    for x in range(6):
        test = [r.split(",")[3] for r in standards if int(r.split(",")[2]) == x]
        train = [r for r in standards if int(r.split(",")[2]) != x]
        assert len(test) == 3 and len(train) == 15
        held = ["sample,L"+str(x)+",,"+y+("," if weighted else "") for y in test]
        trial = "\n".join([header,*train,*held])
        result = parse_result(invoke(cmd, "--text", trial, "--model", "wls" if weighted else "ols"))
        check.verify(trial, result, 10, 2, "level "+str(x))
        decisions = result["trace"]["decisions"]
        estimates = [v["estimate"] for v in decisions]
        flags = [v["position"] for v in decisions]
        if 0 < x < 5:
            errors.extend(v-x for v in estimates)
        folds.append(dict(x=x, estimates=estimates, positions=flags))
    assert len(errors) == 12
    return dict(folds=folds, interior_mae=sum(map(abs,errors))/12,
                interior_rmse=sqrt(sum(v*v for v in errors)/12),
                interior_excluded=sum(p in ("below_range","above_range") for f in folds[1:-1] for p in f["positions"]))


def evaluate(n, weighted, cmd, check, out):
    stem, curve, xu, yu, limit, minimum, note = hg_batch(n, weighted)
    path = ROOT / "examples" / (stem+".csv")
    text = path.read_text(encoding="utf-8")
    model = "wls" if weighted else "ols"
    args = ["--file",str(path),"--rsd",limit,"--min-replicates",minimum,"--curve-id",curve,
            "--model",model,"--note",note,"--x-unit",xu,"--y-unit",yu]
    exports = {}
    for ext in ("json","html","csv"):
        p = out / (path.stem+"."+ext)
        invoke(cmd,*args,"--format",ext,"--out",p)
        raw = p.read_bytes()
        assert raw == (ROOT / "examples/reports" / p.name).read_bytes()
        exports[ext] = raw.decode("utf-8")
    report = parse_result(exports["json"])
    validate_html(exports["html"], report)
    validate_csv(exports["csv"], report)
    check.verify(text,report,limit,minimum,curve)
    f,d = report["fit"],report["trace"]["diagnostics"]
    assert (f["n"],d["levels"],d["df_pure_error"],d["df_lack_of_fit"]) == (18,6,12,4)
    groups = report["quality"]
    assert [q["sample_id"] for q in groups] == [f"S{n}",*[f"S{n}+{k}" for k in (1,2,3)]]
    assert all(g["n_total"]==3 for g in groups)
    assert [g["n_valid"] for g in groups] == [3,3,3,0 if n == 2 and not weighted else 3]
    observed = groups[0]["mean"]
    # For a like-for-like comparison report only increments with all three
    # replicates in range. The unspiked sample has no known true value.
    recovery = [100*(q["mean"]-observed)/x if q["n_valid"]==3 else None
                for x,q in enumerate(groups[1:],1)]
    sse = sum(s["residual"]**2 for s in report["standards"])
    cv = cross_validate(text,cmd,weighted,check)
    folded = json.loads(invoke(cmd, *args, "--format","validation"))
    check_folds(text,folded,check)
    assert abs(cv["interior_mae"]-folded["interior_mae"]) < 1e-14
    for expected, actual in zip(cv["folds"], folded["folds"], strict=True):
        assert expected["estimates"] == [r["estimate"] for r in actual["readings"]]
        assert expected["positions"] == [r["position"] for r in actual["readings"]]
    if not weighted:
        # Reconcile the workbook's own means-based delta-Abs regression and
        # separately replay the fixed divisor used in its E18:E20 cells.
        workbook_slope, workbook_intercept, divisor = (
            (0.10891428571428574, -0.003174603174603219, Q("0.108")) if n == 1 else
            (0.12227619047619047, -0.018301587301587263, Q("0.1173")))
        blank = sum(Q(r.split(",")[3]) for r in text.splitlines()[1:4])/3
        raw_sample = sum(Q(r.split(",")[3]) for r in text.splitlines()[19:22])/3
        assert abs(f["slope"]+workbook_slope)<1e-15
        assert abs((float(blank)-f["intercept"])-workbook_intercept)<1e-15
        print(curve, "worksheet ΔAbs/constant",float((blank-raw_sample)/divisor),
              "refitted Abs with intercept",observed)
    print(curve, "unknown mean",observed,"RSD %",groups[0]["rsd_percent"],
          "last spike count",groups[-1]["n_valid"],"recovery %",recovery)
    print("  full unweighted SSE",sse,"descriptive F",d["lack_of_fit_f"],
          "held-out 1..4 MAE/RMSE",cv["interior_mae"],cv["interior_rmse"],
          "excluded",cv["interior_excluded"])
    return dict(curve=curve,source_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                fit=f,diagnostics=d,unweighted_sse=sse,quality=groups,
                apparent_spike_recovery_percent=recovery,holdout=cv)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--target", choices=("wasm","native","js"), default="wasm")
    ap.add_argument("--release",action="store_true")
    ap.add_argument("--out",type=Path,help="optional new folder for the twelve reports and comparison")
    args = ap.parse_args()
    if not __debug__:
        raise SystemExit("Python assertions required")
    data = SNAPSHOT.read_bytes()
    assert hashlib.sha256(data).hexdigest() == SNAPSHOT_HASH
    for path, raw in datasets(data):
        assert path.read_bytes() == raw
    cmd=command(args.target,args.release)
    checks=Check()
    with TemporaryDirectory() as tmp:
        out=Path(tmp)
        if args.out:
            out=args.out.resolve()
            out.mkdir(parents=True, exist_ok=False)
        comparison=[evaluate(n,w,cmd,checks,out) for n in (1,2) for w in (False,True)]
        (out/"comparison.json").write_bytes((json.dumps(comparison,ensure_ascii=False,indent=2,allow_nan=False)+"\n").encode())
        print("PASS two published batches, 4 model runs, 12 exports, 24 level holdouts,",
              checks.n,"numeric comparisons, max",checks.max_ulp,"ULP")
        if args.out:
            print("Results",out)


if __name__=="__main__":
    main()
