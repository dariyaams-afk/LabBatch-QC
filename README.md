# LabBatch QC / 实验批次校准与质控
MoonBit-first offline calibration and replicate QC prototype. 当前是可运行原型，未经过真实实验验证。

## Quick start
Requires MoonBit CLI (tested on Moon 0.1.20261218). Run:
```sh
moon check
moon test
moon run cmd/main
moon run cmd/main -- "$(cat examples/known_line.csv)" 5 3
```
Windows PowerShell: `moon run cmd/main -- (Get-Content examples/known_line.csv -Raw) 5 3`

Arguments: CSV text, optional RSD limit percentage (default 10), minimum valid replicates (default 2). This prototype passes CSV text as one argument; large files are not supported yet. Success returns JSON; invalid input exits 2. No external packages or network calls.

## Input and output
Header: `kind,id,concentration,response`. Record kinds: `standard` and `sample`. Standards need finite non-negative concentration; sample concentration must be blank. Response must be finite. IDs group repeated sample measurements, and row numbers preserve lineage. UTF-8 plain text and CRLF supported; quoted CSV, embedded commas and multiline cells are not supported. Use one consistent concentration unit and one response unit per batch.

## Methods
- Unweighted least squares y = a*x+b, including fitted intercept. At least three standard rows, varying x/y, nonzero slope. R² = 1−SSE/SST. Every standard retains observed/predicted response and residual.
- Unknown x=(y−b)/a. Beyond min/max calibrated concentration, flag and retain the original estimate but exclude from summary. No silent deletion.
- Valid replicates grouped by sample ID: mean, sample SD (n−1 denominator) and RSD = SD/abs(mean) ×100%. Mean zero means undefined RSD. User specifies thresholds; no universal laboratory limits are claimed.
- Missing JSON value = unavailable, not zero. Flagged results require review; assess calibration suitability, uncertainty and experimental procedures independently. LOD/LOQ and large-file import are planned, not currently implemented.

## Reproducible example
`examples/known_line.csv`: synthetic y=2x+1; A estimates 1 and 1.1, mean 1.05, sample SD ~0.07071, RSD ~6.734%; B estimates 4 outside the 0–3 calibration range and is flagged. `examples/negative_slope.csv` exercises inverse slope. Both JSON reports included. Synthetic examples are not real laboratory measurements.

## Scope and provenance
Original prototype produced with AI assistance; participants must understand and review implementation. Licensed under Apache-2.0. No copied third-party code except toolchain-generated template; no private data. Submission and acceptance are not yet completed. See PROJECT_PROPOSAL.md and VERIFICATION.txt.
