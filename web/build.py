"""Build a standalone file:// / Pages application from the current MoonBit module."""
import argparse
import base64
import csv
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(ROOT / "verification"))
from examples import BATCHES  # shared CLI fixture parameters

LABELS = {
    "hg_s1": ("Hg²⁺ 测定 · 样品 S1", "加标组的重复性", "公开实验"),
    "hg_s2": ("Hg²⁺ 测定 · 样品 S2", "高端外推与模型选择", "公开实验"),
    "aitc_log": ("SERS · AITC 水样", "整水平留出 · 已知加标", "公开标曲"),
    "pb570": ("Pb²⁺ 标准曲线", "570 nm · 仅标准点", "公开标曲"),
    "uv_vis": ("UV–Vis 吸光度", "十进制端点", "合成示例"),
    "fluorescence": ("荧光猝灭", "负斜率与复测", "合成示例"),
    "parallel_qc": ("平行样质控", "欠测与零均值", "合成示例"),
    "edge_wls": ("加权标曲判界", "同一浮点值的两种判断", "合成示例"),
}


def bundled_inputs():
    records = {}
    with (ROOT / "examples/public/hg/raw_cells.csv").open(encoding="utf-8", newline="") as f:
        cells = list(csv.DictReader(f))
    for stem, curve, xu, yu, limit, minimum, note in BATCHES:
        path = ROOT / "examples" / (stem + ".csv")
        key = path.stem
        group = key[:-4] if key.startswith("hg_") and key.endswith("_wls") else key
        title, caption, origin = LABELS[group]
        record = dict(title=title, caption=caption, origin=origin, group=group, filename=path.name,
                      source=path.read_bytes().decode("utf-8"), model="wls" if key.endswith("_wls") else "ols",
                      curve=curve, xu=xu, yu=yu, limit=str(limit), minimum=str(minimum), note=note)
        if group.startswith("hg_"):
            record["cells"] = [row for row in cells if row["batch"] == group[-1]]
            assert len(record["cells"]) == len(record["source"].splitlines())-1
        if key == "aitc_log":
            with (ROOT / "examples/public/sers/areas.csv").open(encoding="utf-8", newline="") as f:
                areas = list(csv.DictReader(f))
            record["positions"] = {row["substrate_id"]:[r["band_area"] for r in areas
                                   if r["substrate_id"] == row["substrate_id"]] for row in areas}
            assert len(record["positions"]) == 21
        records[key] = record
    return records


def b64(data):
    return base64.b64encode(data).decode("ascii")


def build():
    subprocess.run(["moon", "build", "--target", "js", "--release", "cmd/web"], cwd=ROOT, check=True)
    module = ROOT / "_build/js/release/build/cmd/web/web.js"
    code = module.read_text(encoding="utf-8")
    # A classic Blob worker also works off disk. Only replace the ESM export clause.
    exports = re.search(r"export\s*\{([^}]+)\}\s*;?\s*$", code)
    if not exports or re.search(r"^\s*import\s+", code, flags=re.M):
        raise ValueError("expected a self-contained MoonBit JS module")
    bindings = {api.strip(): internal.strip() for internal, api in
                (item.split(" as ") for item in exports[1].strip().split(","))}
    if set(bindings) != {"evaluate", "decodeFile", "validateLevels"}:
        raise ValueError(bindings)
    worker = code[:exports.start()] + "\n" + "\n".join(
        f"const {api} = {internal};" for api, internal in bindings.items())
    worker += "\n" + (HERE / "worker.js").read_text(encoding="utf-8")
    notice = "\n\n".join(p.read_text(encoding="utf-8") for p in (
        ROOT / "LICENSE", HERE / "NOTICE", HERE / "SOURCES.md"))
    ui = (HERE / "ui.js").read_text(encoding="utf-8")
    css = (HERE / "style.css").read_text(encoding="utf-8")
    if "</script" in ui.lower() or "</style" in css.lower():
        raise ValueError("unsafe script or stylesheet terminator")
    parts = dict(SCRIPT=ui, STYLE=css, MODULE=b64(worker.encode()), LICENSE=b64(notice.encode()),
                 HASH=b64(hashlib.sha256(ui.encode()).digest()),
                 BATCHES=json.dumps(bundled_inputs(), ensure_ascii=False, separators=(",",":")).replace("<",r"\u003c"))
    doc = (HERE / "index.template.html").read_text(encoding="utf-8")
    for key, value in parts.items():
        token = "@@"+key+"@@"
        if doc.count(token) != 1:
            raise ValueError(token)
        doc = doc.replace(token, value)
    dest = HERE / "dist/index.html"
    dest.parent.mkdir(exist_ok=True)
    dest.write_bytes(doc.encode())
    for path in (module, dest):
        print(path.relative_to(ROOT).as_posix(), path.stat().st_size, hashlib.sha256(path.read_bytes()).hexdigest())
    return dest


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--refresh-offline",action="store_true",help="also replace the checked-in single-file copy")
    mode.add_argument("--check-offline",action="store_true",help="require byte identity with the pinned compiler build")
    args = parser.parse_args()
    result = build()
    offline = HERE / "LabBatch-QC.html"
    if args.refresh_offline:
        offline.write_bytes(result.read_bytes())
    if args.check_offline:
        if result.read_bytes()!=offline.read_bytes():
            raise SystemExit("offline snapshot mismatch; verify compiler and rebuild with --refresh-offline")
        print("PASS checked-in web/LabBatch-QC.html is a byte-for-byte rebuild")
