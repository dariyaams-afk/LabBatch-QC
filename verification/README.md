# Replaying LabBatch-QC 0.3.0

The checks execute compiled MoonBit. Python 3.10+ is the reference and test driver. Node 22.13+ handles the JS CLI. The external browser tests need the locked Playwright driver and a real Chrome-family browser.

~~~sh
moon version --all
moon check --deny-warn
moon build
moon test
moon fmt --check
python3 verification/compatibility.py
python3 verification/hg_source.py
python3 verification/case_study.py
python3 verification/sers.py
~~~

Run `python3 verification/gate.py --clean --cases 16` from an unchanged Git checkout. Omit `--clean` for a source archive. `--tree <40 hex digits>` is a separate pre-commit mode. It checks the index tree, the working files against that tree, and untracked files before and after the run. It labels output as an uncommitted tree on a base commit. This does not attest to remote CI.

Use `--full` for the independent [spectral project](../downstream/README.md) and [real browser checks](../web/README.md). The full path needs access to the three pinned public dependencies unless their ZIPs are cached under `_build/upstream`. In CI the pinned rc3 release rebuilds the checked-in offline application byte-for-byte. A newer compiler can generate different JS. Review it before refreshing the snapshot.

| Script | Evidence and limitations |
|---|---|
| [compatibility.py](compatibility.py) | Verifies the baseline test files, 15 signatures and 6 records. `--baseline /path/to/old/main` also compares complete legacy JSON and CSV bytes on the same commands. |
| [weighted.py](weighted.py) | Seven fixed adversarial designs, two real inputs and seed 5721171. Compares centered Fraction fits, weighted level decomposition, exact positions, eligibility, errors and aggregate flags. Separately counts scaled, reordered and all-one checks. |
| [levels.py](levels.py) | Recomputes each reduced fit from the remaining observations. Includes interleaving and repeated concentrations written with different decimal exponents. |
| [intervals.py](intervals.py) | Independent centered inversion and exact adjacent-binary64 tests. [critical_values.py](critical_values.py) checks the entire Student table. [simulation.py](simulation.py) replays synthetic repeated experiments and reports withholding. |
| [hg_source.py](hg_source.py) · [case_study.py](case_study.py) | Raw-cell pairs to OLS/WLS, 12 exports, six held levels per model and observed spike increments. `--xlsx` and `--download` belong to the source check. `--out` on the case script requires a new directory. |
| [sers.py](sers.py) | Recomputes peak areas from three [water spectra excerpts](../examples/public/sers/README.md). `--archive` verifies each window against the original supplementary archive. |
| [resources.py](resources.py) | Exact byte limit, over-limit files and stdin, row diagnostics, escaped exports, large denominator guard. Use `--target wasm`, `js` or `native`. |
| [examples.py](examples.py) | Regenerates reports with the actual CLI, checks bytes, SVG geometry and 43/46-column exports. `--write` replaces generated examples only. |
| [mutations.py](mutations.py) | Temporarily corrupts one formula or guard at a time. `--logs NEW_FOLDER` saves commands, raw failed assertions, changes and two compiled endpoint reports. Use `--mutation-logs NEW_FOLDER` on the main gate. |
| [benchmark.py](benchmark.py) | Seven fresh native processes after warmup, rotating execution order and verifying each output hash. Measures ordinary file output including startup and process high-water working set. |
| [package_check.py](package_check.py) | Rebuild and install the real ZIP through a loopback registry in an empty anonymous home. `--public` separately requires the published version. |
| [downstream.py](downstream.py) | Checks the candidate and each pinned upstream package file. Runs an external module against synthetic JCAMP data and real window excerpts. `--public --all` uses the public registry without a local fallback. |

The main gate can also take `--dai path.docx --norris Norris.dat --hg source.xlsx --sers supplements.zip`. Each is optional, hash-checked and kept outside the repository. No raw workbook or user lab data is sent to a network service during analysis.

# Independent numeric checks

Run in the repository root with Python 3.10+ and the standard library only. On Windows, substitute `py` for `python3`.

```sh
moon build --target wasm
python3 verification/verify.py --target wasm --cases 96
moon build --target native --release
python3 verification/verify.py --target native --release --cases 96
```

Other targets are `js` (Node 22.13+) and `wasm-gc` (text input). The runner launches the compiled program in a separate process, tests successful and deliberately failing invocations, verifies the original input lines, and checks each individual standard, sample, group, inclusion flag and QC flag. Do not run Python with `-O`.

## How the comparison is independent

* The MoonBit implementation accumulates scaled integer moments. For OLS, the small-data oracle uses Python fractions for a weighted sum of pairwise secant slopes, omitting vertical pairs, and averages the individual intercepts. It evaluates every residual and calculates R² from residual and total sums of squares. The production implementation uses the squared correlation identity. Sample variance in the oracle uses all distinct pairs, with denominator n(n−1). Square roots use Decimal at 100 significant digits.
* The extra comparison of a **raw** inverse checks the stated binary64 contract using the published coefficients. It is not the independent inverse check. The latter uses the rational reference line above and compares all range decisions exactly.
* Numerical tolerance is one binary64 unit in the last place (ULP) at the rounded reference. This allows the final square-root conversion a last-bit difference, with no fixed absolute floor near zero. Bounds and flags have zero tolerance. The runner reports comparisons and worst error per backend. It counts an expected missing optional as a check. It never adds backends together as distinct unit tests.
* Seed 20261230 varies signs, unequal level counts, interleaved IDs, x and y scales, thresholds and extrapolation. Exact equality, malformed CSV, subnormal, overflow, zero-mean and cancellation stress cases have separate MoonBit tests. This finite exercise is not a proof over all possible inputs.

## Optional checks against the original sources

Obtain the original documents outside the repository. The routine checks their SHA-256 before using any data. A changed file should be reviewed before replacing a pinned digest.

1. [Dai 2026, dataset V1](https://doi.org/10.17632/6wyth849b8.1), Table 1, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See [attribution and units](../examples/public/README.md). The built-in test holds out each row of the transcribed table and fits the remaining five. Only the four interior predictions enter the reported mean absolute error. The optional DOCX check additionally extracts the published table using ZIP/XML and compares all six rows.
2. [NIST/ITL StRD Norris, J. Norris, Calibration of Ozone Monitors](https://www.itl.nist.gov/div898/strd/lls/data/Norris.shtml), [original ASCII file](https://www.itl.nist.gov/div898/strd/lls/data/LINKS/DATA/Norris.dat). This is observed instrument-calibration data. The source does not specify the physical units of x and y. No units are invented. Map the second column to x and the first to response, keep all 36 rows as standards. No blank subtraction, filtering or invented unknowns. The data are used for [NIST's stated numerical assessment purpose](https://www.itl.nist.gov/div898/strd/general/faq.html). See [NIST data terms](https://www.nist.gov/open/license). No upstream Norris data file is redistributed or relicensed under Apache-2.0. The five published rounded values are compared with relative tolerance 10⁻¹⁴, covering rounding at the supplied 15 significant decimal digits. The separate comparison against the independent oracle is still at 1 ULP.

```sh
python3 verification/verify.py --target wasm --cases 96 --norris /path/to/Norris.dat --dai /path/to/original.docx
```

The two file arguments are independent and optional. The numeric checks run offline after installing MoonBit. Full CI also provisions its browser driver and public dependencies. Repeating these calculations does not establish instrument accuracy, method validity, or suitability for compliance decisions.
