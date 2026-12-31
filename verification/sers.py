"""Independent replay of a CC BY 4.0 AITC water calibration from three SERS workbooks.

Read data only. No vendor scripts, cached concentration estimates, or synthetic
data generators are executed. The experimental unit is one substrate/vial.
"""
import argparse
import csv
from decimal import Decimal, localcontext
import hashlib
import io
import json
import math
from pathlib import Path
from xml.etree import ElementTree as XML
from zipfile import ZipFile

from independent import Check
from levels import compare
from verify import ROOT, command, invoke, parse_result

DIR = ROOT / "examples/public/sers"
ZIP = "75da735f953c456943ddc09c4aa92714bd308024f2553de0a000c3b1fb74c9ee"
UPSTREAM = ["c186753dcbf84be56c0066e2bff6e315565c18a45014249d693c68efbcf19f71",
            "4b505b5efb29466bc052dafb0a4faed572be9372939d12fe6094af731cef8d41",
            "e5f895f1ee531b326064c611fb882a94963afafdf7b2458d9f0938ef7ecb76cb"]
BAND_SHA = "30a43cc22332a6bb7fde010daf37c5730a680807d5a4263258f5d9466d1150c5"
PIN = {
    "B1.csv": "5b33a63dbc7a5ae17d0f389eae0af6201f07de21d416d30d3e3e34eaee074d6e",
    "B2.csv": "693ccc1cf383d51f4eb7bb1b137c94211b373c63431f05d3a5a07beccb6a19f5",
    "B3.csv": "86e9b7b16ccd1581d81ec221f440ed25fc3da8b63802622140ea914be8072412",
    "areas.csv": "8901bd0b517f5058c3ed3ebe285b3e447838b8da4a29620c71591bed9a3b20a6",
}
BATCHES = ["B1","B2","B3"]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def cut(raw):
    with ZipFile(io.BytesIO(raw)) as book:
        sheets=XML.fromstring(book.read("xl/workbook.xml")).findall(".//{*}sheet")
        assert sheets[0].get("name")=="AITC_물"
        buf=io.StringIO()
        writer=csv.writer(buf,lineterminator="\n")
        with book.open("xl/worksheets/sheet1.xml") as src:
            for _,row in XML.iterparse(src):
                if not row.tag.endswith("}row"):
                    continue
                assert len(row)==37
                line=int(row.get("r"))
                if line==1:
                    writer.writerow(["xlsx_row","shift_cm-1",*["".join(c.itertext()) for c in row[2:]]])
                else:
                    x=row[0].findtext("{*}v")
                    if Decimal(2060)<=Decimal(x)<=Decimal(2225):
                        assert all(c.get("t")=="n" and c.find("{*}f") is None for c in row)
                        writer.writerow([line,x,*[c.findtext("{*}v") for c in row[2:]]])
                row.clear()
        return buf.getvalue().encode()


def extract(path):
    assert sha(path.read_bytes())==ZIP, "wrong research archive"
    snapshots={}
    with ZipFile(path) as z:
        for i,batch in enumerate(BATCHES,1):
            raw=z.read(f"jafr_r1_analysis/raw/single_AuZIF-8_peaks_Batch{i}.xlsx")
            assert sha(raw)==UPSTREAM[i-1]
            snapshots[batch+".csv"]=cut(raw)
        all_areas=z.read("jafr_r1_analysis/data/band_areas.csv")
        assert sha(all_areas)==BAND_SHA
        reader=csv.DictReader(io.StringIO(all_areas.decode("utf-8")))
        out=io.StringIO()
        writer=csv.writer(out,lineterminator="\n")
        writer.writerow(["source_row",*reader.fieldnames])
        for r in reader:
            if r["analyte"]=="AITC" and r["matrix"]=="water" and Decimal(r["conc_M"])>0:
                assert r["sheet"]=="AITC_물" and not r["blank_type"]
                writer.writerow([reader.line_num,*r.values()])
        snapshots["areas.csv"]=out.getvalue().encode()
    return snapshots


def channels(batch):
    with (DIR/(batch+".csv")).open(encoding="utf-8",newline="") as f:
        data=list(csv.reader(f))
    labels=data[0][2:]
    assert len(set(labels))==len(labels)==35
    rows=sorted(([Decimal(v) for v in row[1:]] for row in data[1:]),key=lambda r:r[0])
    assert len(set(r[0] for r in rows))==len(rows)
    return labels, rows


def area(points):
    # Fit the baseline through two window centroids, then integrate at
    # observed knots only. Do not interpolate additional boundary points.
    def anchor(lo,hi):
        selected=[(x,y) for x,y in points if lo<=x<=hi]
        return tuple(sum(a)/len(a) for a in zip(*selected))
    x0,y0=anchor(2060,2085)
    x1,y1=anchor(2200,2225)
    band=[(x,y-y0-(y1-y0)*(x-x0)/(x1-x0)) for x,y in points if 2100<=x<=2185]
    return sum((xb-xa)*(ya+yb)/2 for (xa,ya),(xb,yb) in zip(band,band[1:]))


def substrates():
    with (DIR/"areas.csv").open(encoding="utf-8",newline="") as f:
        table=list(csv.DictReader(f))
    assert len(table)==105
    maximum=Decimal(0)
    for batch in BATCHES:
        labels,rows=channels(batch)
        for level in range(7):
            molar=Decimal(10)**(level-9)
            entries=[r for r in table if r["batch"]==batch and Decimal(r["conc_M"])==molar]
            assert sorted(int(r["position"]) for r in entries)==[1,2,3,4,5]
            assert len({r["substrate_id"] for r in entries})==1
            areas=[]
            for r in entries:
                col=labels.index(r["column"])+1
                assert col==level*5+int(r["position"])
                exact=area([(row[0],row[col]) for row in rows])
                published=Decimal(r["band_area"])
                err=abs(exact-published)
                assert err<Decimal("1e-7"),(batch,r["column"],exact,published)
                maximum=max(maximum,err)
                areas.append(published)
            yield (batch,entries[0]["substrate_id"],level,sum(areas)/5)
    print("PASS 105 anchor-corrected band areas vs published table, max abs",maximum,"tolerance 1e-7")


def make(standards,log=True):
    lines=["kind,id,concentration,response"]
    for _,name,level,y in standards:
        lines.append(f"standard,{name},{level if log else 10**level},{y:f}")
    return "\n".join(lines)+"\n"


def test(cmd, records):
    # Responses have the same units in both models. x-scale errors do not.
    checks=Check()
    for transformed in (False,True):
        text=make(records,transformed)
        result=parse_result(invoke(cmd,"--text",text))
        checks.verify(text,result,10,2,"SERS")
        assert not result["samples"] and result["fit"]["n"]==21
        cv=json.loads(invoke(cmd,"--text",text,"--format","validation"))
        compare(text,cv,checks)
        errors=[]
        for batch in BATCHES:
            training=make([r for r in records if r[0]!=batch],transformed)
            fold=parse_result(invoke(cmd,"--text",training))
            checks.verify(training,fold,10,2,batch)
            f=fold["fit"]
            for source,_,level,obs in records:
                if source==batch:
                    x=level if transformed else 10**level
                    errors.append(f["slope"]*x+f["intercept"]-float(obs))
        assert len(errors)==21
        print("AITC", "log10(c/1 nM)" if transformed else "nM", result["fit"],
              "interior MAE in x units",cv["interior_mae"],
              "leave-one-batch-out response RMSE",math.sqrt(sum(e*e for e in errors)/len(errors)))
    print("PASS 3 batches x 7 known levels; no unknown samples.",checks.n,"numeric checks, max",checks.max_ulp,"ULP")


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--archive",type=Path,help="original JAFR-D-26-03850_Supplementary_Data_and_Code.zip")
    parser.add_argument("--write",action="store_true",help="refresh pinned excerpts from the verified upstream ZIP")
    parser.add_argument("--target",choices=("wasm","native","js","wasm-gc"),default="wasm")
    parser.add_argument("--release",action="store_true")
    args=parser.parse_args()
    if not __debug__ or (args.write and not args.archive):
        raise SystemExit("assertions required; --write requires --archive")
    if args.archive:
        data=extract(args.archive)
        print("Verified original archive",ZIP,"and three XLSX digests")
    else:
        data={name:(DIR/name).read_bytes() for name in PIN}
        print("Offline replay from pinned water-window extracts")
    assert {name:sha(raw) for name,raw in data.items()}==PIN
    for name,raw in data.items():
        if args.write:
            DIR.mkdir(exist_ok=True,parents=True)
            (DIR/name).write_bytes(raw)
        assert (DIR/name).read_bytes()==raw
    with localcontext() as ctx:
        ctx.prec=70
        records=list(substrates())
    assert len({r[1] for r in records})==len(records)==21
    path=DIR/"aitc_log.csv"
    if args.write:
        path.write_bytes(make(records).encode())
    assert path.read_bytes()==make(records).encode()
    test(command(args.target,args.release),records)


if __name__=="__main__":
    main()
