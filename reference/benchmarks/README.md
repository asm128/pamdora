# Mercado Libre index benchmark evidence

This folder preserves the benchmark code and raw results used to compare the current LLC-generated category index with the former PowerShell-generated reference index.

The benchmark is evidence for the 12,375-row MLA category taxonomy only. It is not a projection of full product-corpus performance.

## Normalized result

With the PowerShell reference cost normalized to `1.000`, the larger validation pass observed:

| Work | LLC relative cost | Observed reduction |
|---|---:|---:|
| Median search | `0.837` | 16.3% |
| Mean search | `0.755` | 24.5% |
| Search p95 | `0.773` | 22.7% |
| `imp`, identical 337 results | `0.723` | 27.7% |
| Page initialization | `1.017` | no demonstrated improvement |

The `imp` result means that, for that measured workload, LLC returned the same rows for 72.3% of the reference computation time. The size of one operation does not diminish the relative saving; repeated operation turns the ratio into capacity and cost. Whether the ratio persists on real product data remains unmeasured.

## Code

- `scripts/Benchmark-FactorNine-MercadoLibre.ps1` runs alternating page-load and repeated search measurements.
- `scripts/Test-FactorNine-MercadoLibre.ps1` verifies each standalone website offline through Chrome DevTools.
- `scripts/ChromeDevTools.ps1` is the existing CDP transport and screenshot facility imported by both harnesses.
- `scripts/Build-PowerShellReferenceIndex.ps1` reproduces the superseded historical reference artifact only.
- The active LLC artifact generator remains [`tools/Build-MercadoLibreCategoryIndex.ps1`](../../tools/Build-MercadoLibreCategoryIndex.ps1).

The two measurement scripts preserve the benchmark logic that produced the evidence. Their dependency load was changed from the original absolute Foldwright task path to the repository-local copy so the branch remains self-contained. No measurement or aggregation behavior changed.

## Results

- `results/primary-benchmark.json`: all 3,200 measured searches per version and 20 page loads per version from the first pass.
- `results/primary-summary.json`: first-pass aggregation.
- `results/validation-benchmark.json`: all 4,800 measured searches per version and 20 page loads per version across 12 alternating browser realms.
- `results/validation-summary.json`: validation aggregation.
- `results/gui-current-result.json`: current LLC website GUI state and offline proof.
- `results/gui-reference-result.json`: historical reference website GUI state and offline proof.

Absolute timings remain in the raw evidence for reproduction. Comparisons should use normalized cost and retain the dataset, query, browser, cache, and ordering conditions.

## Run

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\reference\benchmarks\scripts\Benchmark-FactorNine-MercadoLibre.ps1 -OutputDirectory <evidence-directory>
```

The harness requires Google Chrome at the path recorded in the script. It uses no Node.js, npm, Python, server, or runtime network request during search.
