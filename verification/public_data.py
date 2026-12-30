"""Rebuild the input for independent checks from the cited upstream files."""
from pathlib import Path
import hashlib
from xml.etree import ElementTree as ET
from zipfile import ZipFile
from fractions import Fraction as Q

NIST = "5ab6906c68a9c4b2eb1661c0cd7d2a09f5a469a6d4e05b6b691f190f5f7b944f"
DAI = "a04ca0ece2220a116034f1413642801e95efaf7e247c4919bba0b1153aa11362"
HEADER = "kind,id,concentration,response\n"


def raw_data(path, sha):
    data = Path(path).read_bytes()
    if hashlib.sha256(data).hexdigest() != sha:
        raise ValueError(f"source differs from documented SHA-256: {path}")
    return data


def norris_text(path):
    lines = raw_data(path, NIST).decode("ascii").splitlines()
    pairs = [line.split() for line in lines[60:96]]
    assert len(pairs) == 36 and all(len(pair) == 2 for pair in pairs)
    return HEADER + "".join(f"standard,N{i:02d},{x},{y}\n"
                            for i, (y, x) in enumerate(pairs, 1))


def dai_text(path):
    raw_data(path, DAI)
    with ZipFile(path) as doc:
        root = ET.fromstring(doc.read("word/document.xml"))
    rows = root.find(".//{*}tbl").findall("{*}tr")
    values = [["".join(t.text or "" for t in cell.iter()
                       if t.tag.endswith("}t")).strip()
               for cell in row.findall("{*}tc")] for row in rows]
    assert "mg/L" in values[0][0] and "Abs" in values[0][1]
    assert len(values) == 7
    assert [Q(row[0]) for row in values[1:]] == list(range(6))
    return HEADER + "".join(f"standard,Pb-{i},{x},{y}\n"
                            for i, (x, y) in enumerate(values[1:]))

