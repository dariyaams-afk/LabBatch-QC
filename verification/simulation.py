"""Optional synthetic check of single-use intervals under their stated model.

All datasets here are artificial. Repeated draws measure performance of a
procedure, never the number of independent unit tests or of real experiments.
"""
import argparse
from collections import Counter
import json
import math
import random
import subprocess

from intervals import HEADER
from verify import command

SEED = 610317


def run(n, weighted, x_true):
    seed = SEED + int(weighted)*100 + int(x_true*10)
    rng = random.Random(seed)
    counts=Counter()
    cli=command("native",True,"examples/inverse95")
    weights=[1,4,1,2,4,2] if weighted else [1]*6
    sample_w=2 if weighted else 1
    def reading(x,w):
        return format(2+3*x+rng.gauss(0,0.12/math.sqrt(w)), ".15g")
    for _ in range(n):
        rows=[HEADER+(",weight" if weighted else "")]
        for x,w in enumerate(weights):
            rows.append(f"standard,L{x},{x},{reading(x,w)}"+(f",{w}" if weighted else ""))
        values=[reading(x_true,sample_w) for _ in range(3)]
        args=["--wls-normal",str(sample_w)] if weighted else ["--ols-normal"]
        p=subprocess.run([*cli,*args,"\n".join(rows),*values],capture_output=True,timeout=20)
        out=json.loads(p.stdout)
        if p.returncode == 2:
            assert out["unavailable"].startswith(("reading ","interval_outside_calibration","unbounded_inverse_set"))
            counts[out["unavailable"].split(":")[0]]+=1
        else:
            p.check_returncode()
            counts["cover" if out["lower"]<=x_true<=out["upper"] else "miss"]+=1
    reported=counts["cover"]+counts["miss"]
    print(json.dumps(dict(seed=seed, model="WLS" if weighted else "OLS", x=x_true, n=n,
                          returned=reported,counts=dict(counts),
                          fraction_among_returned=counts["cover"]/reported if reported else None)),flush=True)


if __name__=="__main__":
    ap=argparse.ArgumentParser()
    ap.add_argument("--draws",type=int,default=1000)
    args=ap.parse_args()
    if not __debug__ or args.draws < 1:
        raise SystemExit("positive draw count and assertions required")
    for x in (2.3,0.08):
        for wls in (False,True):
            run(args.draws,wls,x)
