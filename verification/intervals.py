"""Check the compiled interval example using a centered, rational Fieller form."""
import argparse
import collections
import csv
from decimal import Decimal, localcontext
from fractions import Fraction as Q
import json
import math
import random

from critical_values import upper
from verify import command, invoke

SEED = 957123
HEADER = "kind,id,concentration,response"


def expected(standards, ys, t, precision):
    w = sum(p[2] for p in standards)
    xm = sum(x*k for x,_,k in standards)/w
    ym = sum(y*k for _,y,k in standards)/w
    sxx = sum(k*(x-xm)**2 for x,_,k in standards)
    slope = sum(k*(x-xm)*(y-ym) for x,y,k in standards)/sxx
    s2 = sum(k*((y-ym)-slope*(x-xm))**2 for x,y,k in standards)/(len(standards)-2)
    xhat = xm+(sum(ys)/len(ys)-ym)/slope
    lo,hi = min(x for x,_,_ in standards),max(x for x,_,_ in standards)
    for i,y in enumerate(ys,1):
        if not lo <= xm+(y-ym)/slope <= hi:
            return f"reading {i}: outside_calibration"
    if not s2:
        return "zero_residual_variance"
    g = t*t*s2/(slope*slope*sxx)
    if g >= 1:
        return "unbounded_inverse_set"
    center = xm+(xhat-xm)/(1-g)
    h = 1/(len(ys)*precision)+1/w
    radius2 = g*((xhat-xm)**2 + (1-g)*sxx*h)/(1-g)**2
    if center < lo or center > hi or min((center-lo)**2,(hi-center)**2)<radius2:
        return "interval_outside_calibration"
    return xhat, center, radius2


def compare_bounds(actual, center, radius2):
    # Test exact inclusion and tightness without any square-root approximation.
    # The floats immediately inside the returned bounds must cross the respective roots.
    for key,sign in [("lower",-1),("upper",1)]:
        val = actual[key]
        assert math.isfinite(val)
        offset = sign*(Q(val)-center)
        assert offset >= 0 and offset**2 >= radius2, (key, actual)
        inner = math.nextafter(val, -sign*math.inf)
        offset = sign*(Q(inner)-center)
        assert offset < 0 or offset**2 < radius2, (key,actual,inner)


def verify(target,release,cases):
    cmd=command(target,release,"examples/inverse95")
    rng=random.Random(SEED)
    hist=collections.Counter()
    with localcontext() as ctx:
        ctx.prec=70
        critical={}
        def trial(text, responses, precision=None):
            rows=list(csv.reader(text.splitlines()))[1:]
            vals=[(Q(row[2]),Q(row[3]),Q(row[4]) if precision is not None else Q(1)) for row in rows]
            df=len(rows)-2
            if df not in critical:
                critical[df]=upper(df)
            expected_t=critical[df]
            expected_result=expected(vals,list(map(Q,responses)),Q(expected_t),Q(precision or "1"))
            options=["--wls-normal",precision] if precision is not None else ["--ols-normal"]
            reason=isinstance(expected_result,str)
            actual=json.loads(invoke(cmd,*options,text,*responses,code=2 if reason else 0))
            if reason:
                assert actual=={"unavailable":expected_result},(actual,expected_result)
                hist[expected_result]+=1
            else:
                estimate,center,radius2=expected_result
                assert actual["critical_t"]==expected_t and actual["df"]==df
                assert actual["readings"]==len(responses) and actual["sample_weight"]==(precision or "1")
                assert actual["estimate"]==float(estimate)
                compare_bounds(actual,center,radius2)
                hist["bounded"]+=1

        def text(rows,weighted):
            return "\n".join([HEADER+(",weight" if weighted else "")]+[
                f"standard,S{i},{x},{y}"+(","+w if weighted else "") for i,(x,y,w) in enumerate(rows)])
        fixed=[("0","0.98","1"),("1","3.01","2"),("2","5.04","1"),("3","6.99","4"),("4","8.98","1")]
        for weighted in (False,True):
            for ys in (["4.95","5.02","5.03"],["1.01"],["11"],["3.2000000000000000000001"]):
                trial(text(fixed,weighted),ys,"2.25" if weighted else None)
        trial(text([("0","1","1"),("1","2","1"),("2","3","1")],False),["2"])
        trial(text([("0","1","1"),("1","4","2"),("2","5","1")],True),["3"],"1")
        for scale in ("e-400","e400"):
            trial(text([(x,y,w+scale) for x,y,w in fixed],True),["4.95","5.02","5.03"],"2"+scale)
        # Tiny and huge coordinates, and all 128 entries of the critical table via critical_values.py.
        for e in (-290,290):
            trial(text([(x+"e"+str(e),y,w) for x,y,w in fixed],True),["5.3"],"2.25")
        for i in range(cases):
            n=130 if i==0 else rng.randint(3,24)
            sign=(-1)**(i//2)
            weighted=i%2==0
            exponent=rng.choice([-90,-7,-1,0,50,90])
            noise=rng.choice([2,5,20,100,300])
            rows=[(str(k),str(sign*100*k+1000+rng.randint(-noise,noise))+"e"+str(exponent),
                   str(rng.randint(1,500))+"e-2") for k in range(n)]
            # Avoid an exactly flat synthetic design.
            if len(set(y for x,y,w in rows))==1:
                rows[-1]=(str(n-1),"9999e"+str(exponent),"1")
            pivot=round(1000+sign*100*(n-1)*rng.choice((.05,.25,.45,.5,.65,.8,.93)))
            values=[str(pivot+rng.randint(-6,6))+"e"+str(exponent) for _ in range(rng.randint(1,6))]
            trial(text(rows,weighted),values,str(rng.randint(1,99))+'e-1' if weighted else None)
    print("PASS inverse95",target,"draws",cases,"seed",SEED,"fixed 14",dict(hist),
          "tight outward binary64 bounds checked by exact rationals")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--target",choices=("wasm","wasm-gc","js","native"),default="wasm")
    parser.add_argument("--release",action="store_true")
    parser.add_argument("--cases",type=int,default=32)
    args=parser.parse_args()
    if not __debug__ or args.cases<1:
        raise SystemExit("positive case count and Python assertions required")
    verify(args.target,args.release,args.cases)
