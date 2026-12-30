"""End-to-end native CLI measurements, including startup, input and JSON output."""
from decimal import Decimal
import json
from pathlib import Path
import platform
from statistics import median
import subprocess
import tempfile
import time

from verify import ROOT, command

def main():
    cmd = command("native", True)
    print(platform.platform(),platform.machine(),platform.processor())
    print("commit",subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT,text=True).strip())
    print(subprocess.check_output(["moon","version","--all"],cwd=ROOT,text=True).strip())
    with tempfile.TemporaryDirectory(prefix="qc-bench-") as tmp:
        path = Path(tmp)/"generated.csv"
        for count in (100, 1000, 10000, 50000):
            groups = count//5
            rows = ["kind,id,concentration,response","standard,L,0,0.1",
                    "standard,M,1,0.2","standard,H,2,0.3"]
            for i in range(count):
                rows.append(f"sample,S{i%groups},,{(Decimal(100+i%205)/1000):.3f}")
            path.write_bytes(("\n".join(rows)+"\n").encode())
            args = [*cmd,"--file",str(path),"--min-replicates","3","--rsd","5"]
            warm = subprocess.check_output(args, cwd=ROOT, timeout=120)
            result = json.loads(warm)
            assert len(result["quality"]) == groups and len(result["samples"]) == count
            assert sum(g["n_valid"] for g in result["quality"]) == sum(i%205 <= 200 for i in range(count))
            del result
            def once():
                start = time.perf_counter_ns()
                subprocess.run(args, cwd=ROOT, check=True, stdout=subprocess.DEVNULL, timeout=120)
                return round((time.perf_counter_ns()-start)/1e6, 3)
            once()
            times = [once() for _ in range(7)]
            print(json.dumps(dict(samples=count,groups=groups,source_bytes=path.stat().st_size,
                                  stdout_bytes=len(warm),runs_ms=times,median_ms=median(times))),flush=True)


if __name__ == "__main__":
    main()
