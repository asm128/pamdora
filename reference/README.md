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

With the PowerShell reference cost normalized to `1.000`, the larger validation pass observed LLC median search cost `0.837`, mean cost `0.755`, and p95 cost `0.773`. For the identical-result `imp` query, LLC cost was `0.723`: the same 337 rows for 27.7% less computation time. Page initialization cost was `1.017`, so no startup improvement is claimed.

The LLC build had a lower median in all 12 alternating trials. The exact `computadoras`, `limpieza`, `MLA86838`, and zero-result `zzzzzz` comparisons also returned identical result counts and were faster with LLC. These are substantial measured reductions for this taxonomy workload; their persistence on a full product corpus remains unmeasured.

There is also a result-quality difference. Unaccented `vehiculos` returns 3,360 rows with LLC and zero with the reference because LLC includes the normalized alias. Broad `i` and `im` prefixes also differ because the LLC vocabulary contains additional aliases.

The structured comparison is in [comparison.json](comparison.json). The complete benchmark code and raw evidence are preserved in [benchmarks](benchmarks/README.md).
