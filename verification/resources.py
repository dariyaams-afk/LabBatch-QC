"""Process-level defensive input tests; no system files or network required."""
import argparse
import csv
import io
import json
from pathlib import Path
import tempfile

from verify import command, invoke, parse_result

HEADER = b"kind,id,concentration,response\n"
LINE = HEADER + b"standard,L,0,1\nstandard,M,1,3\nstandard,H,2,5\n"


def coprime_design():
    # Many distinct denominators pressure the optional partition, not the fit.
    pairs = [f"standard,S,{i},{2*i},1\nstandard,T,{i},{2*i+1},{(1<<225)+2*i}\n" for i in range(110)]
    return ("kind,id,concentration,response,weight\n"+"".join(pairs)+"sample,A,,30,\n").encode()


def test(target, release):
    cmd=command(target,release)
    with tempfile.TemporaryDirectory() as tmp:
        src=Path(tmp)/"source.csv"
        out=Path(tmp)/"should-not-exist.json"

        def error(data,expected,*extra,stdin=False):
            src.write_bytes(data)
            args = ["--file","-" if stdin else src,"--out",out,*extra]
            text=invoke(cmd,*args,code=2,stdin=data if stdin else None)
            assert text.startswith("ERROR:") and expected in text, text[:256]
            assert not out.exists() and src.read_bytes()==data
            print("REJECT",target, "stdin" if stdin else "file", len(data),text.strip()[:130])

        error(LINE+b'sample,"X\n'+b'Y'*8300+b'",,2\n',"row 5: CSV record exceeds")
        error(LINE+b'sample,"xx\x00",,2\n',"row 5: unexpected control")
        error(LINE+b'sample,"bad\nentry"x,,2\n',"row 6: text after closing")
        error(LINE+b'sample,\xf0\x80\x80\x80,,1\n',"row 5: invalid UTF-8 at byte "+str(len(LINE)+8))
        error(LINE+b'sample,Q,,9e9999999999999999\n',"row 5: decimal exponent")
        error(LINE+b'sample,Q,,9\n', "metadata too long","--note","A"*513)
        error(LINE+b'sample,A,,2\n'*99998, "row 100002: CSV exceeds 100000")
        large=b" "*(16*1024*1024+1)
        for stdin in (False, True):
            error(large,"16 MiB",stdin=stdin)
        # Exactly 16 MiB, padded by short empty lines (the parser ignores them).
        m=16*1024*1024-len(LINE)
        src.write_bytes(LINE+(b" "*4095+b"\n")*(m//4096)+b" "*(m%4096))
        assert parse_result(invoke(cmd,"--file",src))["fit"]["n"]==3
        print("ACCEPT",target, "exactly",src.stat().st_size,"bytes")
        src.write_bytes(coprime_design())
        doc=parse_result(invoke(cmd,"--file",src,"--model","wls"))
        d=doc["trace"]["diagnostics"]
        assert d["flags"]==["diagnostic_denominator_limit"],d
        assert d["sse"]>0 and d["residual_sd"]>0
        assert all(key not in d for key in ("pure_error_ss","lack_of_fit_ss","lack_of_fit_f"))
        assert doc["samples"][0]["valid"]
        print("PASS 110-level WLS denominator guard (fit and SSE kept, no misleading partition)")
        # Data must not create executable report elements or extra spreadsheet cells.
        src.write_bytes(LINE+b'sample,"=cmd",,3\nsample,"</title><img src=x>",,5\n')
        html=invoke(cmd,"--file",src,"--format","html")
        assert "<img" not in html and "&lt;img src=x&gt;" in html
        rows=list(csv.DictReader(io.StringIO(invoke(cmd,"--file",src,"--format","csv"),newline="")))
        assert rows[-2]["id"]=="'=cmd" and rows[-2]["raw_record"]=='sample,"=cmd",,3'
        assert len(rows)==5 and all(None not in row and len(row)==43 for row in rows)
        print("PASS defensive CSV/HTML escaping",target)


if __name__=="__main__":
    ap=argparse.ArgumentParser()
    ap.add_argument("--target",choices=("native","wasm","js"),default="native")
    ap.add_argument("--release",action="store_true")
    a=ap.parse_args()
    if not __debug__:
        raise SystemExit("Python assertions required")
    test(a.target,a.release)
