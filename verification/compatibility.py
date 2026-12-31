"""Keep v0.2.0 tests, public signatures and constructible records intact."""
import argparse
import hashlib
import json
from pathlib import Path
import random
import re
import subprocess
from verify import command, random_case, ROOT


def verify():
    info=json.loads((ROOT/"tests/regression/compat_020.json").read_bytes())
    assert info["base"]=="45fb2a172666c1f4cf09fdb049e75ea8e42ce45d"
    n=0
    for name,digest in info["tests"].items():
        data=(ROOT/name).read_bytes()
        assert hashlib.sha256(data).hexdigest()==digest, name
        n+=len(re.findall(rb"(?m)^test ",data))
    assert n==51
    api=(ROOT/"pkg.generated.mbti").read_text(encoding="utf-8")
    for decl in info["constructors"]:
        assert decl in api,decl
    for entry in info["signatures"]:
        module, signature=entry.split("/",1)
        file=ROOT/("" if module=="root" else module)/"pkg.generated.mbti"
        assert signature in file.read_text(encoding="utf-8").splitlines(), entry
    print("PASS",info["base"],n,"original tests unchanged,",len(info["signatures"]),
          "signatures and",len(info["constructors"]),"constructible records retained")
    names=[]
    for folder in ("","report","cmd/main","examples/import_demo","examples/inverse95"):
        for testfile in sorted((ROOT/folder).glob("*test.mbt")):
            names.extend(re.findall(r'(?m)^test "([^"]+)"',testfile.read_text(encoding="utf-8")))
    assert len(names)==len(set(names)) and n<=len(names)
    print("Named root-module tests",len(names))
    return len(names)


def compare(old, draws):
    new=command("native",True)
    assert subprocess.check_output([old,"--version"]).strip()==b"LabBatch-QC 0.2.0"
    rng=random.Random(20261230)
    texts=[f.read_text(encoding="utf-8") for f in sorted((ROOT/"examples").glob("*.csv")) if "wls" not in f.name]
    texts.extend(random_case(rng,i) for i in range(draws))
    for i,text in enumerate(texts):
        for fmt in ("json","csv"):
            args=["--text",text,"--format",fmt,"--rsd","5","--min-replicates","3"]
            a=subprocess.check_output([old,*args],timeout=30)
            b=subprocess.check_output([*new,*args],timeout=30)
            assert a==b,(i,fmt)
    print("PASS same-input native 0.2.0 vs candidate OLS:",len(texts),"batches,",len(texts)*2,
          "identical JSON and CSV outputs. HTML has new labels.")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--baseline",type=Path,help="0.2.0 native executable")
    parser.add_argument("--cases",type=int,default=64)
    a=parser.parse_args()
    if not __debug__ or a.cases<1:
        raise SystemExit("assertions and positive sample count required")
    verify()
    if a.baseline:
        compare(a.baseline.resolve(), a.cases)
