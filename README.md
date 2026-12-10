# Factor Nine Focus

[Open the roadmap dashboard](index.html)

[Read the canonical roadmap data](roadmap.json)

[Open the previous PowerShell-indexed reference build](reference/index.html)

## Mercado Libre local category index

`mercadolibre-categories.js` contains the official MLA category table and an LLC-generated word index. It is loaded directly by `index.html`, so search works from `file:///` without a server or runtime request.

Regenerate it with the repository tool, the official `/sites/MLA/categories/all` JSON, and the existing LLC `website-index` executable:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\Build-MercadoLibreCategoryIndex.ps1 -Source <mla-categories-all.json> -Target .\mercadolibre-categories.js -Indexer <website-index.exe> -WorkRoot <evidence-directory>
```

The PowerShell tool prepares tabular rows and invokes the existing LLC executable for word extraction and postings. It does not implement a parallel indexer.

## Version comparison

The root website is the current LLC-indexed build. `reference/` preserves the complete previous website and its exact PowerShell-generated index artifact for direct comparison. Both are standalone `file:///` sites and link to each other from the Mercado Libre title bar.

See [the reference notes](reference/README.md) for the explanation and [the comparison data](reference/comparison.json) for the measured values.

## Local drive search

The Drive Search viewport reuses the MLA Catalog result interface with LLC `idx` word dictionaries for `D:\` and `E:\`. The generated machine-local artifact trees are intentionally ignored because they contain this workstation's indexed paths.

`idx` writes one `index.lli` per folder. Each shard stores only its direct children as one metadata byte plus the bare file or folder name. Parent folders retain descendant terms through the existing `llc_index` dictionary facilities, so a search loads only matching child shards rather than one drive-sized artifact.

Build the binary folder indexes, then export their matching iframe trees with the rebuilt Release `idx.exe`:

```powershell
idx.exe D:\ <D-index-folder>
idx.exe E:\ <E-index-folder>
idx.exe -w -- <D-index-folder> .\drive-index\d D:\
idx.exe -w -- <E-index-folder> .\drive-index\e E:\
```

Open `index.html` through `file:///` after generation. Hidden same-folder iframes deliver LLC-generated shards with `postMessage`; there is no `fetch`, web server, or JavaScript reimplementation of indexing or persistence.
