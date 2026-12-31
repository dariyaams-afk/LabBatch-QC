"""Check repository links and ensure the displayed release and API stay aligned."""
from pathlib import Path
import re
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
BASE = "https://github.com/dariyaams-afk/LabBatch-QC/"
VERSION = "0.3.0"


def main():
    if not __debug__:
        raise SystemExit("Python assertions must be enabled")
    files = [ROOT/f for f in ("README.md", "CHANGELOG.md", "CONTRIBUTING.md", "PROJECT_PROPOSAL.md")]
    for tree in ("examples","docs","verification","web","downstream"):
        files.extend(p for p in (ROOT/tree).rglob("*.md") if "node_modules" not in p.parts)
    links = 0
    for doc in files:
        text = doc.read_text(encoding="utf-8")
        for link in re.findall(r"\]\(([^)\n]+)\)", text):
            if link.startswith(("#","mailto:")):
                continue
            if link.startswith((BASE+"blob/main/", BASE+"tree/main/")):
                path = ROOT/unquote(urlsplit(link.split("/main/",1)[1]).path)
            elif link.startswith("https://raw.githubusercontent.com/dariyaams-afk/LabBatch-QC/main/"):
                path = ROOT/unquote(urlsplit(link.split("/main/",1)[1]).path)
            elif link.startswith(("http:", "https:")):
                continue
            else:
                path = doc.parent/unquote(urlsplit(link).path)
            assert path.resolve().is_relative_to(ROOT) and path.exists(), (doc,link)
            links += 1
    for name in ("README.md", "CHANGELOG.md", "moon.mod", "cmd/main/main.mbt", "trace.mbt",
                 "report/html.mbt", "verification/package_check.py"):
        assert VERSION in (ROOT/name).read_text(encoding="utf-8"), name
    interface = (ROOT/"pkg.generated.mbti").read_text(encoding="utf-8")
    for item in ("analyze","fit","parse_csv","run_csv","audit_csv","audit_weighted_csv","Calibration::estimate","Calibration::inverse_interval95"):
        assert "pub fn "+item+"(" in interface
    for original in ("Estimate","Fit","Observation","Report","Residual","SampleQC"):
        assert "pub(all) struct "+original+" {" in interface
    print(f"PASS {len(files)} documents / {links} local links and release markers")


if __name__ == "__main__":
    main()
