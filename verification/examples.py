"""Generate or compare offline reports with the actual MoonBit executable."""
import argparse
import csv
from html.parser import HTMLParser
import io
from pathlib import Path
from tempfile import TemporaryDirectory
from verify import ROOT, command, invoke, parse_result
from independent import Check

def hg_batch(n, weighted):
    note = (f"公开 UV–Vis 复算，SMPL {n}。Fadhilah, Sulistyarti & Wiryawan (2026) "
            "doi:10.17632/b2g644nf5z.1 · https://creativecommons.org/licenses/by/4.0/ 。"
            "重排原始吸光度并拟合，+k 为加标 k mg/L。仅表示测定液，需复核失拟。")
    if n == 2:
        note += " Raw S2 加标标签为 s1，按 SMPL 2 对照归组，身份待核。"
    if weighted:
        note += f" 以 S{3-n} 各水平 3 次读数的方差倒数做敏感性分析，权重未经方法验证。"
    return (f"public/hg/hg_s{n}"+("_wls" if weighted else ""),
            f"Hg-S{n}-"+("WLS" if weighted else "OLS"),"mg/L","Abs",5,3,note)


BATCHES = (
    hg_batch(2, False), hg_batch(2, True), hg_batch(1, False), hg_batch(1, True),
    ("public/sers/aitc_log","SERS-AITC","log10(c / 1 nM)","积分面积",10,2,
     "公开 SERS 水样加标标曲，无未知样。Lee, Lim & Ha (2026) doi:10.17632/fdkcn5m5fh.1 · "
     "https://creativecommons.org/licenses/by/4.0/ 。每个基底五个位置取平均，原始峰面积转录后按对数浓度等权复算。"),
    ("edge_wls", "WLS-Edge", "mg/L", "a.u.", 5, 2, "合成反例 · 权重 1、2、1，展示精确端点和真实外推。"),
    ("uv_vis", "UV-01-CAL", "mg/L", "吸光度", 5, 3, "合成示例 · UV–Vis 吸光度与十进制端点"),
    ("fluorescence", "FL-01-CAL", "µmol/L", "a.u.", 5, 3, "合成示例 · 荧光猝灭与负斜率工作区"),
    ("parallel_qc", "QC-01-CAL", "mg/L", "a.u.", 5, 3, "合成示例 · 交错平行样、欠测与零均值"),
    ("public/pb570", "Dai570", "mg/L", "吸光度", 10, 2,
     "公开校准数据 · Hongguang Dai (2026), Calibration curve for Pb(II) concentration, "
     "Table 1, V1, DOI 10.17632/6wyth849b8.1, CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ 。增加行类型与 ID，数值未变。"),
)


class ChartParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.charts = []
        self.tables = []
        self.ids = set()
        self.targets = set()

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        assert tag not in {"script", "iframe", "img", "link", "object", "form"}
        assert not any(k.startswith("on") for k in attrs)
        if "id" in attrs:
            assert attrs["id"] not in self.ids
            self.ids.add(attrs["id"])
        if tag == "a":
            assert attrs["href"].startswith("#")
            self.targets.add(attrs["href"][1:])
        if tag == "svg":
            self.charts.append([])
        if tag == "circle":
            self.charts[-1].append((int(attrs["data-row"]), float(attrs["cx"]), float(attrs["cy"])))
        if tag == "table":
            self.tables.append(attrs.get("id"))


def validate_html(page, doc):
    parser = ChartParser()
    parser.feed(page)
    parser.close()
    assert parser.targets <= parser.ids
    assert "standards" in parser.tables
    assert ("measurements" in parser.tables) == bool(doc["samples"])
    assert len(parser.charts) == 2
    points = doc["standards"]
    abs_max = max(abs(p["residual"]) for p in points)
    y = [v for p in points for v in (p["observed"],p["predicted"])]
    f = doc["fit"]
    for i, chart in enumerate(parser.charts):
        assert len(chart) == f["n"]
        left = min(x for _, x, _ in chart)
        assert 0 < left < 520
        for p, (row,xdraw,ydraw) in zip(points,chart,strict=True):
            assert row == p["row"]
            yrel = (p["observed"] - min(y))/(max(y)-min(y))
            if i:
                yrel = (1+p["residual"]/abs_max)/2 if abs_max else 0.5
            xrel = (p["concentration"] - f["min_x"])/(f["max_x"]-f["min_x"])
            assert abs(xdraw - (left + (520-left)*xrel)) <= 0.0101
            assert abs(ydraw - (186 - 157*yrel)) <= 0.0101
    assert "NaN" not in page and "Infinity" not in page


def validate_csv(data, doc):
    reader = csv.DictReader(io.StringIO(data, newline=""))
    rows = list(reader)
    w = doc["trace"].get("weighting")
    assert len(reader.fieldnames) == len(set(reader.fieldnames)) == (46 if w else 43)
    weights = iter(w["weights"]) if w else None
    assert len(rows) == len(doc["trace"]["records"])
    standards = iter(doc["standards"])
    samples = iter(doc["samples"])
    decisions = iter(doc["trace"]["decisions"])
    groups = {q["sample_id"]:q for q in doc["quality"]}
    for row, src in zip(rows,doc["trace"]["records"],strict=True):
        assert None not in row and None not in row.values()
        obs = src["observation"]
        assert int(row["row"]) == obs["row"] and row["kind"] == obs["kind"]
        assert row["raw_record"] == src["raw_record"] and row["id"] == obs["id"]
        assert int(row["end_row"]) == src["end_row"]
        assert row["curve_id"] == doc["trace"]["curve_id"]
        assert float(row["response"]) == obs["response"]
        for key in ("slope","intercept","r2","min_x","max_x"):
            assert float(row[key]) == doc["fit"][key]
        if w:
            assert row["model"] == "wls" and row["weight_normalization"] == "mean_one"
            assert row["weight"] == (next(weights) if row["kind"] == "standard" else "")
        if row["kind"] == "standard":
            p = next(standards)
            assert float(row["residual"]) == p["residual"]
            assert float(row["predicted"]) == p["predicted"] and row["used"] == ""
        else:
            p = next(samples)
            d = next(decisions)
            q = groups[row["id"]]
            assert p["valid"] == (row["valid"] == "true")
            assert int(row["n_valid"]) == q["n_valid"] and int(row["n_total"]) == q["n_total"]
            assert row["qc_flags"] == "|".join(q["flags"]) and row["flag"] == p["flag"]
            assert row["position"] == d["position"] and row["reason"] == d["reason"]
            for key, obj in [("used", d), ("estimate", d), ("mean", q), ("sd", q), ("rsd_percent", q)]:
                assert (float(row[key]) if row[key] else None) == obj.get(key)
            assert float(row["inverse_raw"]) == p["concentration"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true", help="update only generated examples/reports files")
    ap.add_argument("--target", choices=("wasm","native","js"), default="wasm")
    args = ap.parse_args()
    if not __debug__:
        raise SystemExit("Python assertions must be enabled")
    cmd = command(args.target, False)
    final = ROOT/"examples/reports"
    if args.write:
        final.mkdir(exist_ok=True)
    checks = Check()
    with TemporaryDirectory() as tmp:
        for stem, curve, xunit, yunit, threshold, minimum, note in BATCHES:
            path = ROOT/"examples"/(stem+".csv")
            weighted = stem.endswith("_wls")
            outputs = {}
            for fmt in ("json","csv","html"):
                dest = Path(tmp)/(path.stem+"."+fmt)
                invoke(cmd, "--file", path, "--model", "wls" if weighted else "ols", "--rsd", threshold, "--min-replicates", minimum,
                       "--curve-id", curve, "--x-unit", xunit, "--y-unit", yunit,
                       "--note", note, "--format", fmt, "--out", dest)
                raw = dest.read_bytes()
                outputs[fmt] = raw.decode("utf-8")
                if args.write:
                    (final/dest.name).write_bytes(raw)
                else:
                    assert raw == (final/dest.name).read_bytes(), f"{dest.name} differs; regenerate examples"
            doc = parse_result(outputs["json"])
            assert (doc["trace"]["x_unit"],doc["trace"]["y_unit"],doc["trace"]["note"]) == (xunit,yunit,note)
            checks.verify(path.read_text(encoding="utf-8"),doc,threshold,minimum,stem)
            validate_csv(outputs["csv"],doc)
            validate_html(outputs["html"],doc)
            assert ("输入权重" in outputs["html"]) == weighted
            print(f"PASS {stem}: JSON, {46 if weighted else 43}-field CSV and both SVG plots ({doc['fit']['n']} points each)")
    print(f"PASS {len(BATCHES)*3} generated reports and {checks.n} reference checks")


if __name__ == "__main__":
    main()
