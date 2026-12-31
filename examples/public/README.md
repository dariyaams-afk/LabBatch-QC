# Public chemical measurements

* [Two UV–Vis batches with unknowns and spike replicates](hg/README.md) include original cell tokens, paired sheet references, weight provenance and a documented source-label discrepancy.
* [Headspace SERS](sers/README.md) includes raw spectral windows, band area checks and per-substrate averaging for known concentrations only.

## Independent absorbance trace, 570 nm

The six standard rows in [pb570.csv](pb570.csv) transcribe **Table 1** in Hongguang Dai (2026), *Calibration curve for Pb(II) concentration*, Mendeley Data, V1, [DOI 10.17632/6wyth849b8.1](https://doi.org/10.17632/6wyth849b8.1). [Dataset](https://data.mendeley.com/datasets/6wyth849b8/1) licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). This attribution and license apply to this data separately from the Apache-2.0 program.

The original file is `Calibration curve for Pb(II) concentration.docx`, SHA-256 `a04ca0ece2220a116034f1413642801e95efaf7e247c4919bba0b1153aa11362`. The columns are concentration in mg/L and absorbance (dimensionless) at 570 nm. We added row kind, IDs and the LabBatch header. We preserved the numbers, including the nonzero response at 0 mg/L. No blank subtraction, forcing through zero, digitizing from the figure, invented unknowns or inferred replicates.

Run `moon run cmd/main -- --file examples/public/pb570.csv --curve-id Dai570`. This gives a calibration-only report. There are no within-level replicates, so the pure-error degrees of freedom are zero. R² alone cannot validate the working interval. The verification harness can compare the CSV against the original table and hold out each standard once. Held-out standards are checks of the computation, not new experimental results or validation of a laboratory method. The author and repository do not endorse this software.
