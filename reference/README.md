# Previous Mercado Libre index reference

[Open this reference build](index.html)

[Open the current LLC-indexed build](../index.html)

This folder preserves the complete previous Pamdora website as a historical comparison target. It is a `REFERENCE`, not the active implementation. The root website remains canonical.

## Artifact identity

| Property | Previous reference | Current root |
|---|---:|---:|
| Rows | 12,375 | 12,375 |
| Index producer | PowerShell postings implementation | LLC `website-index` / `llc_index` |
| Terms | 20,903 | 24,212 |
| Bytes | 3,066,299 | 3,011,432 |
| SHA-256 | `bac40d064c8d2733f07c87b2b9e402873b844e2f8a21a16c95cce31bee78587e` | `b9b55a551db2e41d98daa6cf16d64cee2e476209e3a008bd375864c333e8abf5` |

Both versions use the same browser-side postings consumer, result rendering, and desktop GUI. Their intended difference is the generated dictionary/posting data and its producer. The benchmark evidence records whether those data differences materially affect load time, search latency, or result sets.

## What LLC changes

The current root delegates index construction to the existing LLC `website-index` / `llc_index` facilities. The reference artifact was produced by the former PowerShell regex tokenizer and postings implementation.

LLC produced 15.8% more searchable terms, but 24.4% fewer posting entries: 125,961 instead of 166,720. Its average posting list is 5.20 rows instead of 7.98, and the complete JavaScript artifact is 1.79% smaller. LLC also emits normalized aliases. For example, it stores both `vehículos` and `vehiculos`; the reference stores only the accented token.

The browser search and result renderer are otherwise the same. The reference copy differs only in provenance enforcement, visible version labels, and navigation back to the current build. Therefore the measured search difference belongs to the generated index artifact, not a replacement browser search implementation.

## Measured result

Two independent offline Chrome runs measured 8,000 searches per version and 40 page loads per version. Each search run alternated version order and included warmup cycles.

The larger validation pass used 12 alternating browser realms and 4,800 measured searches per version:

| Full input and render time | LLC current | PowerShell reference | LLC reduction |
|---|---:|---:|---:|
| Median | 3.60 ms | 4.30 ms | 16.3% |
| Mean | 3.71 ms | 4.92 ms | 24.5% |
| 95th percentile | 7.50 ms | 9.70 ms | 22.7% |

The LLC build had a lower median in all 12 alternating trials. For the screenshot query `imp`, both versions returned the same 337 rows; LLC measured 4.70 ms median versus 6.50 ms. The exact `computadoras`, `limpieza`, `MLA86838`, and zero-result `zzzzzz` comparisons also returned identical result counts and were faster with LLC.

Page-load medians were effectively tied: 311 ms for LLC and 306 ms for the reference in the validation run, with much larger run-to-run noise. The evidence supports a search-response improvement, not a page-load improvement.

There is also a result-quality difference. Unaccented `vehiculos` returns 3,360 rows with LLC and zero with the reference because LLC includes the normalized alias. Broad `i` and `im` prefixes also differ because the LLC vocabulary contains additional aliases.

The structured numbers are in [comparison.json](comparison.json). Full raw evidence is stored in the Offerwright task record under `evidence/accomplishments/reference-comparison` and `reference-comparison-validation`.
