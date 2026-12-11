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

`idx --sharded` writes one LLC global root, bounded route indexes, and one numbered leaf index per folder. Every binary `.lli` folder leaf stores only its direct children as one metadata byte plus the bare file or folder name. The root owns the complete route list, and every route owns its complete source-folder-path list; each route position addresses its numbered leaf without reproducing source names in the index tree.

The browser export keeps every standalone folder artifact and also folds each route's owned leaf payloads into that route's iframe page. Leaf payloads project the binary entries into separate plain-string `files` and `folders` arrays, so the web representation carries neither Base64 nor a repeated type byte. Pamdora therefore registers every folder index while loading only the bounded route iframe set from `file:///`.

Build the binary folder indexes, then export their matching iframe trees with the rebuilt Release `idx.exe`:

```powershell
idx.exe --sharded -- D:\ <D-index-folder>
idx.exe --sharded -- E:\ <E-index-folder>
idx.exe --sharded -w -- <D-index-folder> .\drive-index\d D:\
idx.exe --sharded -w -- <E-index-folder> .\drive-index\e E:\
```

Open `index.html` through `file:///` after generation. A bounded hidden-iframe queue loads every generated index page: roots enumerate every route, and routes enumerate every folder leaf. Search reads the complete loaded LLC dictionaries without walking the folder hierarchy. There is no `fetch`, web server, or JavaScript reimplementation of indexing or persistence.

## Local C++ content search

The same Drive Search viewport also consumes the recursive per-folder `content.lli` dictionaries. This first content corpus accepts only `.cpp` and `.h` files; `.txt`, `.log`, `.js`, `.json`, and other contents are not indexed.

`idx` inflates each existing LLC dictionary and exports it as a matching iframe page. Pamdora registers the already-normalized words from every loaded path leaf and content folder into one in-memory routing dictionary, then resolves a query through that routing dictionary and the owning local dictionary. It does not tokenize files or rebuild LLC postings in JavaScript.

```powershell
idx.exe --recursive --content -- D:\
idx.exe --recursive --content -- E:\
idx.exe --recursive --content -w -- D:\ .\drive-index\content\d D:\
idx.exe --recursive --content -w -- E:\ .\drive-index\content\e E:\
```

The generated `content.lli` files and iframe trees remain machine-local and ignored. The page loads them through hidden iframes, without `fetch`, a server, or runtime file requests beyond those local iframe documents.
