# Factor Nine Focus

[Open the roadmap dashboard](index.html)

[Read the canonical roadmap data](roadmap.json)

## Mercado Libre local category index

`mercadolibre-categories.js` contains the official MLA category table and an LLC-generated word index. It is loaded directly by `index.html`, so search works from `file:///` without a server or runtime request.

Regenerate it with the repository tool, the official `/sites/MLA/categories/all` JSON, and the existing LLC `website-index` executable:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\Build-MercadoLibreCategoryIndex.ps1 -Source <mla-categories-all.json> -Target .\mercadolibre-categories.js -Indexer <website-index.exe> -WorkRoot <evidence-directory>
```

The PowerShell tool prepares tabular rows and invokes the existing LLC executable for word extraction and postings. It does not implement a parallel indexer.
