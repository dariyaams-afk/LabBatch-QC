"""Brute-force level deletion. No moment subtraction or analytic update in this oracle."""
import argparse
import csv
from fractions import Fraction as Q
import json
import random

from independent import Check, solve, solve_wls
from verify import ROOT, command, invoke

SEED = 20261231


def compare(text, doc, check):
    source=list(csv.reader(text.splitlines()))
    weighted=len(source[0])==5
    assert doc["model"]==("wls" if weighted else "ols")
    standards=[(i,Q(r[2]),Q(r[3]),Q(r[4]) if weighted else Q(1))
               for i,r in enumerate(source[1:],2) if r[0]=="standard"]
    levels=list(dict.fromkeys(x for _,x,_,_ in standards))
    errors=[]
    outside=0
    for x,fold in zip(levels,doc["folds"],strict=True):
        train=[(u,y) for _,u,y,_ in standards if x!=u]
        weights=[w for _,u,_,w in standards if x!=u]
        removed=[(i,y) for i,u,y,_ in standards if x==u]
        endpoint=x in (min(levels),max(levels))
        assert fold["endpoint"]==endpoint
        assert fold["concentration"]==float(x)
        assert fold["rows"]==[i for i,_ in removed]
        ref=solve_wls(train,weights) if weighted else solve(train)
        assert "unavailable" not in fold
        for field in ("slope","intercept","r2"):
            check.value(field,fold["fit"][field],ref[field])
        lo,hi=min(p[0] for p in train),max(p[0] for p in train)
        assert fold["fit"]["n"]==len(train)
        assert fold["fit"]["min_x"]==float(lo) and fold["fit"]["max_x"]==float(hi)
        diffs=[]
        for (row,y),r in zip(removed,fold["readings"],strict=True):
            estimate=(y-ref["intercept"])/ref["slope"]
            error=estimate-x
            position=("below_range" if estimate<lo else "above_range" if estimate>hi else
                      "lower_endpoint" if estimate==lo else "upper_endpoint" if estimate==hi else "interior")
            assert r["position"]==position and r["row"]==row
            check.value("estimate",r.get("estimate"),estimate)
            check.value("error",r.get("error"),error)
            assert r["flag"]==("ok" if lo<=estimate<=hi else "out_of_range")
            if not endpoint:
                outside+=int(not lo<=estimate<=hi)
                errors.append(abs(error))
            diffs.append(abs(error))
        check.value("fold mae",fold.get("mae"),sum(diffs)/len(diffs))
    assert doc["interior_n"]==len(errors) and doc["interior_extrapolations"]==outside
    check.value("validation mae",doc.get("interior_mae"),sum(errors)/len(errors))


def draws(n):
    for name in ("hg_s1","hg_s1_wls","hg_s2","hg_s2_wls"):
        yield name,(ROOT/f"examples/public/hg/{name}.csv").read_text(encoding="utf-8")
    rng=random.Random(SEED)
    for case in range(n):
        weighted=case%2==0
        head="kind,id,concentration,response"+(",weight" if weighted else "")
        rows=["sample,A,,0"+("," if weighted else "")]
        sign=-1 if (case//2)%2 else 1
        for i in range(rng.randint(4,9)):
            for j in range(rng.randint(1,4)):
                x=f"{10*i}e-1" if j else str(i)
                y=100+sign*i*40+rng.randint(-16,16)
                w=f",{rng.randint(1,100)}e{rng.randint(-6,6)}" if weighted else ""
                rows.append(f"standard,{i}-{j},{x},{y}{w}")
        rng.shuffle(rows)
        yield f"fold-{case}","\n".join([head,*rows])


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--target",choices=("wasm","wasm-gc","native","js"),default="wasm")
    ap.add_argument("--release",action="store_true")
    ap.add_argument("--cases",type=int,default=24)
    args=ap.parse_args()
    if not __debug__ or args.cases<1:
        raise SystemExit("positive case count and assertions required")
    cmd=command(args.target,args.release)
    count=0
    check=Check()
    for label,text in draws(args.cases):
        model="wls" if text.splitlines()[0].endswith(",weight") else "ols"
        doc=json.loads(invoke(cmd,"--text",text,"--model",model,"--curve-id",label,"--format","validation"))
        assert label==doc["curve_id"]
        compare(text,doc,check)
        count+=len(doc["folds"])
    print("PASS level deletion",args.target,"draws",args.cases,"seed",SEED,"4 published-data model runs,",
          count,"brute-force reduced fits,",check.n,"numeric checks, max",check.max_ulp,"ULP")


if __name__=="__main__":
    main()
