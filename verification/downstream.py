"""Install four verified packages in a clean, unrelated MoonBit project and run it."""
import argparse
from contextlib import nullcontext
import csv
import json
import hashlib
import io
from pathlib import Path
import shutil
import subprocess
import tempfile
import urllib.request
from zipfile import ZipFile

from sers import channels, BATCHES, DIR
from package_check import ROOT, NAME, VERSION, MOON, isolated, inspect_archive, local_registry

EXTERNAL = {
    "Qjoy127/moonspectralprep": ("0.3.5", "24720354462a6126cfc995567d2dfaf39623825bc94d4fccc60c1fbc3e1fd7e1"),
    "zbhzs1/moonjcamp": ("0.4.0", "c02c24db7b119cb7cc42fff3be61a780f630a26011ce4bfacdd5b4f4557a1519"),
    "hxiuzheng/robust_stats": ("0.2.2", "96c410cdbcebe835bada4074c7fa36b994c3ce3d52979ba90202bd2d7af3ed0b"),
}


def dependencies(cache):
    result = {}
    for name, (version, digest) in EXTERNAL.items():
        dest = cache / (name.split("/")[-1] + ".zip")
        if not dest.exists():
            url = f"https://download.mooncakes.io/user/{name}/{version}.zip"
            print("fetch",url,flush=True)
            with urllib.request.urlopen(url,timeout=60) as response:
                blob = response.read(5_000_000)
            assert hashlib.sha256(blob).hexdigest() == digest, name
            dest.parent.mkdir(parents=True,exist_ok=True)
            dest.write_bytes(blob)
        blob=dest.read_bytes()
        assert hashlib.sha256(blob).hexdigest() == digest, name
        with ZipFile(io.BytesIO(blob)) as z:
            mod=z.read("moon.mod").decode()
            assert f'name = "{name}"' in mod and f'version = "{version}"' in mod
        result[name]=(version,blob)
        print(name,version,len(blob),digest)
    return result


def run(project,env,*args):
    print("$ moon",*args,flush=True)
    p=subprocess.run([str(MOON),*args],cwd=project,env=env,timeout=240,capture_output=True,
                     encoding="utf-8",errors="replace")
    if p.stderr.strip():
        print(p.stderr.strip())
    print(p.stdout.strip())
    p.check_returncode()
    return p.stdout


def replay(project,env,target):
    folder=project/"_build"/target/"debug/build"
    suffix={"wasm":".wasm","wasm-gc":".wasm","js":".js","native":".exe"}[target]
    binary=folder/("spectrum_qc"+suffix)
    # rc3 also emits .exe on Ubuntu. Match verify.command's extensionless fallback.
    if target=="native" and not binary.is_file():
        binary=folder/"spectrum_qc"
    if not binary.is_file():
        raise RuntimeError(f"{binary} not found after moon run: {list(folder.glob('*'))}")
    cmd={"wasm":["moonrun",str(binary),"--"],"wasm-gc":["moonrun",str(binary),"--"],
         "native":[str(binary)],"js":["node",str(binary)]}[target]
    def call(flag, data):
        raw=subprocess.check_output([*cmd,flag,data],cwd=project,env=env,timeout=60)
        return json.loads(raw)
    with (DIR/"areas.csv").open(encoding="utf-8",newline="") as f:
        source={(r["batch"],r["column"]):r for r in csv.DictReader(f)}
    standards=["kind,id,concentration,response"]
    worst=0.0
    for batch in BATCHES:
        headers,rows=channels(batch)
        for level in range(7):
            off=1+level*5
            block="\n".join(",".join(str(v) for v in [r[0],*r[off:off+5]]) for r in rows)
            answer=call("--window",block)
            expected=[source[batch,key] for key in headers[off-1:off+4]]
            assert len({r["substrate_id"] for r in expected})==1
            for r,v in zip(expected,answer["areas"],strict=True):
                worst=max(worst,abs(float(r["band_area"])-v))
            assert abs(answer["response"]-sum(float(r["band_area"]) for r in expected)/5)<1e-7
            standards.append(f'standard,{expected[0]["substrate_id"]},{level},{answer["response"]}')
    assert worst < 1e-7
    fitted=call("--fit-sers","\n".join(standards))
    assert fitted["fit"]["n"]==21 and fitted["validation"]["interior_n"]==15
    assert abs(fitted["fit"]["slope"]-2151.2290645308126)<1e-7
    assert abs(fitted["validation"]["interior_mae"]-0.2772697217579538)<1e-10
    print("PASS",target,"105 real AITC positions -> 21 substrates, max abs area",worst,
          "slope",fitted["fit"]["slope"],"log-scale validation MAE",fitted["validation"]["interior_mae"])


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--public",action="store_true",help="require an already released package, no fallback")
    ap.add_argument("--cache",type=Path,default=ROOT/"_build"/"upstream")
    ap.add_argument("--all",action="store_true",help="also run GC, native and JS")
    args=ap.parse_args()
    if not __debug__:
        raise SystemExit("Python assertions required")
    extra=dependencies(args.cache)
    blob=inspect_archive()
    with tempfile.TemporaryDirectory(prefix="spectrum-") as tmp:
        home,project=Path(tmp)/"anonymous", Path(tmp)/"client"
        home.mkdir()
        project.mkdir()
        for fname in ("moon.pkg","main.mbt","sers.mbt","demo_wbtest.mbt"):
            shutil.copyfile(ROOT/"downstream"/fname,project/fname)
        source=(ROOT/"downstream/moon.mod").read_text(encoding="utf-8")
        assert f'  "{NAME}@{VERSION}",\n' in source
        (project/"moon.mod").write_bytes(source.replace(f'  "{NAME}@{VERSION}",\n',"").encode())
        env=isolated(home)
        if args.public:
            print("PUBLIC: anonymous registry and consumer")
            registry=nullcontext()
        else:
            env.update(NO_PROXY="127.0.0.1,localhost",no_proxy="127.0.0.1,localhost")
            print("LOCAL: pinned external archives and unpublished candidate via loopback")
            registry=local_registry(home, blob, extra)
        with registry:
            run(project,env,"add",NAME+"@"+VERSION)
            assert (project/"moon.mod").read_text(encoding="utf-8").split() == source.split()
            for package, (_, data) in {**extra,NAME:(VERSION,blob)}.items():
                with ZipFile(io.BytesIO(data)) as z:
                    for item in z.namelist():
                        if not item.endswith("/"):
                            assert (project/".mooncakes"/package/item).read_bytes() == z.read(item), item
            print("All four installed sources match pinned ZIPs.")
            run(project,env,"fmt","--check")
            for target in (["wasm","wasm-gc","js","native"] if args.all else ["wasm"]):
                run(project,env,"check","--deny-warn","--target",target)
                summary=run(project,env,"test","--target",target)
                assert "Total tests: 4, passed: 4, failed: 0" in summary
                text=run(project,env,"run",".","--target",target)
                assert "slope=2 intercept=1.5 robust_stats=match" in text
                assert "IR-BAND B1 valid=2/3 last=above_range flags=invalid_replicates,insufficient_replicates" in text
                assert "IR-BAND B2 valid=2/2 last=upper_endpoint flags=rsd_above_limit" in text
                assert "wls,1,mean_one" in text
                replay(project,env,target)
    print("PASS separate spectrum consumer: JCAMP -> corrected band area -> WLS -> two QC batches")


if __name__=="__main__":
    main()
