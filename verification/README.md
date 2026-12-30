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

* The MoonBit implementation accumulates scaled integer moments. The small-data oracle instead uses Python fractions for a weighted sum of pairwise secant slopes, omitting vertical pairs, and averages the individual intercepts. It evaluates every residual and calculates R² from residual and total sums of squares. The production implementation uses the squared correlation identity. Sample variance in the oracle uses all distinct pairs, with denominator n(n−1). Square roots use Decimal at 100 significant digits.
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

The two file arguments are independent and optional. CI can reproduce the synthetic and transcribed-data checks with networking disabled after installing MoonBit. Repeating these calculations does not establish instrument accuracy, method validity, or suitability for compliance decisions.
