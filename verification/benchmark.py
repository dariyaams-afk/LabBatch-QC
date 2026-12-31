"""Measure fresh native processes through creation of an ordinary JSON file.

Windows uses the kernel high-water working-set counter on the retained process
handle, including the startup/exit interval. POSIX uses wait4(2) ru_maxrss.
Neither measure includes the parent harness, SDK build, or browser.
"""
import argparse
import ctypes
from decimal import Decimal
import hashlib
import json
import os
from pathlib import Path
import platform
from statistics import median
import subprocess
import sys
import tempfile
import time

from verify import ROOT, command


def peak_windows(proc):
    from ctypes import wintypes as w
    class Counters(ctypes.Structure):
        _fields_ = [("cb", w.DWORD), ("PageFaultCount",w.DWORD)] + [
            (key,ctypes.c_size_t) for key in ("PeakWorkingSetSize","WorkingSetSize",
            "QuotaPeakPagedPoolUsage","QuotaPagedPoolUsage","QuotaPeakNonPagedPoolUsage",
            "QuotaNonPagedPoolUsage","PagefileUsage","PeakPagefileUsage")]
    get=ctypes.WinDLL("psapi",use_last_error=True).GetProcessMemoryInfo
    get.argtypes=(w.HANDLE,ctypes.POINTER(Counters),w.DWORD)
    get.restype=w.BOOL
    counters=Counters()
    counters.cb=ctypes.sizeof(counters)
    if not get(int(proc._handle),ctypes.byref(counters),counters.cb):
        raise ctypes.WinError(ctypes.get_last_error())
    return counters.PeakWorkingSetSize


def measure(args):
    start=time.perf_counter_ns()
    with subprocess.Popen(args,cwd=ROOT,stdout=subprocess.DEVNULL) as p:
        if os.name=="nt":
            try:
                rc=p.wait(timeout=120)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()
                raise
            end=time.perf_counter_ns()
            peak=peak_windows(p)
        else:
            _,status,accounting=os.wait4(p.pid,0)
            end=time.perf_counter_ns()
            p.returncode=rc=os.waitstatus_to_exitcode(status)
            peak=accounting.ru_maxrss*(1 if sys.platform=="darwin" else 1024)
        if rc:
            raise subprocess.CalledProcessError(rc,args)
        assert peak>0
        return round((end-start)/1e6,3),peak


def make_data(count,weighted):
    column=",weight" if weighted else ""
    rows=["kind,id,concentration,response"+column]
    rows += [f"standard,S{i},{i},0.{i+1}"+(f",{w}" if weighted else "")
             for i,w in enumerate((1,4,2))]
    for i in range(count):
        rows.append(f"sample,S{i%(count//5)},,{Decimal(100+i%205)/1000:.3f}"+("," if weighted else ""))
    return ("\n".join(rows)+"\n").encode()


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--baseline",type=Path,help="native 0.2.0 executable built from 45fb2a1")
    ap.add_argument("--repeats",type=int,default=7)
    ap.add_argument("--sizes",type=int,nargs="+",default=[100,1000,10000,50000])
    opt=ap.parse_args()
    if not __debug__ or opt.repeats<1 or any(n%5 or not 5<=n<=99995 for n in opt.sizes):
        raise SystemExit("positive repeats, multiples of five up to 99995, Python assertions enabled")
    current=command("native",True)[0]
    apps=[("0.3.0-OLS",current,False),("0.3.0-WLS",current,True)]
    if opt.baseline:
        apps.insert(0,("0.2.0-OLS",str(opt.baseline.resolve()),False))
    print(platform.platform(),platform.machine(),platform.processor(), "Python",platform.python_version())
    print("OS peak bytes:", "PeakWorkingSetSize" if os.name=="nt" else "wait4 ru_maxrss")
    for name,exe,_ in apps:
        version=subprocess.check_output([exe,"--version"],encoding="utf-8").strip()
        assert name[:5] in version, (name,version)
        print(name,version,"binary sha256",hashlib.sha256(Path(exe).read_bytes()).hexdigest())
    with tempfile.TemporaryDirectory(prefix="qc-bench-") as tmp:
        for count in opt.sizes:
            times={name:[] for name,_,_ in apps}
            peaks={name:[] for name,_,_ in apps}
            data={w:make_data(count,w) for w in (False,True)}
            sizes={}
            hashes={}
            for w,buf in data.items():
                (Path(tmp)/f"{w}.csv").write_bytes(buf)
            for rep in range(opt.repeats+1):
                rotate=rep%len(apps)
                for name,exe,weighted in apps[rotate:]+apps[:rotate]:
                    src=Path(tmp)/f"{weighted}.csv"
                    dest=Path(tmp)/f"{name}-{count}-{rep}.json"
                    opts=["--model","wls"] if weighted else []
                    args=[exe,"--file",str(src),"--min-replicates","3","--rsd","5","--out",str(dest),*opts]
                    elapsed,peak=measure(args)
                    raw=dest.read_bytes()
                    digest=hashlib.sha256(raw).hexdigest()
                    if rep==0:
                        parsed=json.loads(raw)
                        assert len(parsed["quality"])==count//5 and len(parsed["samples"])==count
                        assert sum(g["n_valid"] for g in parsed["quality"])==sum(i%205<=200 for i in range(count))
                        assert ("weighting" in parsed["trace"])==weighted
                        sizes[name]=len(raw)
                        hashes[name]=digest
                        del parsed
                    else:
                        assert digest==hashes[name],(rep,name)
                        times[name].append(elapsed)
                        peaks[name].append(peak)
                    dest.unlink()
                    del raw
            if opt.baseline:
                assert hashes["0.2.0-OLS"]==hashes["0.3.0-OLS"],"OLS JSON changed"
            for name,_,weighted in apps:
                print(json.dumps(dict(model=name,samples=count,groups=count//5,source_bytes=len(data[weighted]),
                                      json_bytes=sizes[name],sha256=hashes[name],runs_ms=times[name],
                                      peak_bytes=peaks[name],median_ms=median(times[name]),
                                      max_peak_mib=round(max(peaks[name])/1048576,3))),flush=True)


if __name__=="__main__":
    main()
