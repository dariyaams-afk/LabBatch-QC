"""Extract two visible calibration / unknown / spike series from a pinned CC BY 4.0 workbook.

The committed snapshot keeps the exact OOXML value tokens and the cell map,
not personal metadata, print settings or unrelated hidden worksheets.
"""
import argparse
import csv
from decimal import Decimal
import hashlib
import io
import math
from pathlib import Path
import urllib.request
from xml.etree import ElementTree as XML
from zipfile import ZipFile

DIR = Path(__file__).resolve().parents[1] / "examples/public/hg"
SHA256 = "38031e3b8220fec6468543f0a2dfd33a4f68a04d75a8c0cf738f23c6d400d2ef"
NAME = "Sample and Recovery Measurement.xlsx"
ARCHIVE = "https://data.mendeley.com/public-api/zip/b2g644nf5z/download/1"
HEAD = "batch,kind,id,level_or_spike_mg_L,replicate,raw_sheet,raw_label,raw_cell,raw_xml,check_sheet,check_cell,check_xml"
SNAPSHOT = DIR / "raw_cells.csv"
SNAPSHOT_HASH = "695a8e45306c7050fb3c22c249e16dc82fce55b56d0abcb612696b0cbd809db5"


def checked_download():
    request = urllib.request.Request(ARCHIVE, headers={"User-Agent": "LabBatch-QC/0.3.0 (+https://github.com/dariyaams-afk/LabBatch-QC)"})
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read(12_000_001)
    assert len(data) <= 12_000_000
    with ZipFile(io.BytesIO(data)) as z:
        entry, = [item for item in z.infolist() if item.filename.split("/")[-1] == NAME]
        assert entry.file_size == 74646
        return z.read(entry)


def read_book(data):
    assert hashlib.sha256(data).hexdigest() == SHA256, "unknown workbook or version"
    with ZipFile(io.BytesIO(data)) as z:
        names = [s.get("name") for s in XML.fromstring(z.read("xl/workbook.xml")).findall(".//{*}sheet")]
        assert names[5:] == ["Raw S2", "Raw S1", "SMPL 1", "SMPL 2"]
        strings = ["".join(item.itertext()) for item in XML.fromstring(z.read("xl/sharedStrings.xml"))]
        sheets = {}
        for index, name in enumerate(names[5:], 6):
            xml = XML.fromstring(z.read(f"xl/worksheets/sheet{index}.xml"))
            cells = {}
            for cell in xml.findall(".//{*}c"):
                raw = cell.findtext("{*}v")
                if raw is None:
                    continue
                if cell.get("t") == "s":
                    raw = strings[int(raw)]
                cells[cell.get("r")] = (raw, cell.findtext("{*}f"))
            sheets[name] = cells
    return sheets


def extract(data):
    sheets = read_book(data)
    out = io.StringIO()
    writer = csv.writer(out, lineterminator="\n")
    writer.writerow(HEAD.split(","))
    for n in (1, 2):
        raw, check = f"Raw S{n}", f"SMPL {n}"
        r, s = sheets[raw], sheets[check]

        def add(kind, name, level, rep, rc, sc):
            raw_value, raw_formula = r[rc]
            check_value, check_formula = s[sc]
            assert raw_formula is None and check_formula is None
            assert Decimal(raw_value) == Decimal(check_value)
            label, formula = r[("A" if rc.startswith("B") else "D") + rc[1:]]
            assert formula is None
            writer.writerow([n, kind, name, level, rep, raw, label, rc, raw_value, check, sc, check_value])

        assert "mg/L" in s["A3"][0] and s["B3"][0].strip() == "Abs"
        for level in range(6):
            assert s[f"A{level+5}"] == (str(level), None)
            for i in range(3):
                add("standard", f"Std-{level}-{i+1}", level, i+1, f"B{level*3+i+1}", f"{'BCD'[i]}{level+5}")
        for spike in range(4):
            row = 23 + n + spike
            assert s[f"B{row}"] == (str(spike), None)
            for i in range(3):
                sc = f"{'CDE'[i]}{row}"
                if not spike:
                    # The zero addition row references the unspiked readings. Count them once.
                    assert s[sc][1] == f"C{18+i}"
                    sc = f"C{18+i}"
                add("sample", f"S{n}" + (f"+{spike}" if spike else ""), spike, i+1,
                    f"E{3*spike+i+(2 if spike else 1)}", sc)
        print(check, "ΔAbs SLOPE / INTERCEPT", s["B11"], s["B12"], "unknown worksheet formula", s["E18"])
    return out.getvalue().encode("utf-8")


def decimal_abs(raw):
    # Keep only a round-tripping three-place spelling. Never force a higher
    # resolution input into this particular dataset's decimal convention.
    value = format(Decimal(raw), ".3f")
    assert float(raw) == float(value) and abs(Decimal(raw) - Decimal(value)) < Decimal("2e-16")
    return value


def peer_weights(rows):
    """Relative inverse sample variances from the OTHER curve, as exact integers."""
    scatter = []
    for level in range(6):
        values = [int(Decimal(decimal_abs(r["raw_xml"]))*1000) for r in rows
                  if r["kind"] == "standard" and int(r["level_or_spike_mg_L"]) == level]
        assert len(values) == 3
        scatter.append(sum((a-b)**2 for i, a in enumerate(values) for b in values[:i]))
    assert min(scatter) > 0, "zero variance cannot supply a finite weight"
    common = math.lcm(*scatter)
    return [common // s for s in scatter]


def datasets(snapshot):
    reader = csv.DictReader(io.StringIO(snapshot.decode()))
    assert reader.fieldnames == HEAD.split(",")
    rows = {1: [], 2: []}
    for row in reader:
        assert Decimal(row["raw_xml"]) == Decimal(row["check_xml"])
        rows[int(row["batch"])].append(row)
    for n, records in rows.items():
        assert len(records) == 30 and len({r["raw_cell"] for r in records}) == 30
        weights = peer_weights(rows[3-n])
        print(f"S{n}: 18 standards, 3 unspiked, 9 spiked. Sensitivity weights from S{3-n} = {weights}")
        for weighted in (False, True):
            lines = ["kind,id,concentration,response" + (",weight" if weighted else "")]
            for row in records:
                kind = row["kind"]
                x = row["level_or_spike_mg_L"] if kind == "standard" else ""
                fields = [kind, row["id"], x, decimal_abs(row["raw_xml"])]
                if weighted:
                    fields.append(str(weights[int(x)]) if x else "")
                lines.append(",".join(fields))
            name = f"hg_s{n}" + ("_wls" if weighted else "") + ".csv"
            yield DIR / name, ("\n".join(lines) + "\n").encode()


def main():
    ap = argparse.ArgumentParser()
    group = ap.add_mutually_exclusive_group()
    group.add_argument("--xlsx", type=Path)
    group.add_argument("--download", action="store_true", help="fetch only the public Mendeley Data V1 ZIP")
    ap.add_argument("--write", action="store_true", help="regenerate checked-in CSVs from verified source")
    a = ap.parse_args()
    if not __debug__:
        raise SystemExit("Python assertions required")
    if a.xlsx or a.download:
        snapshot = extract(a.xlsx.read_bytes() if a.xlsx else checked_download())
        print("Verified source workbook SHA-256", SHA256, "and 60 Raw ↔ SMPL value pairs")
    else:
        snapshot = SNAPSHOT.read_bytes()
        print("Offline check of pinned raw-cell snapshot. Full XLSX not requested.")
    assert hashlib.sha256(snapshot).hexdigest() == SNAPSHOT_HASH
    for path, data in [(SNAPSHOT, snapshot), *datasets(snapshot)]:
        if a.write:
            path.parent.mkdir(exist_ok=True, parents=True)
            path.write_bytes(data)
        assert path.read_bytes() == data, path.name
        print("MATCH", path.name, hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
