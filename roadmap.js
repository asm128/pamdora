"use strict";

const statusLabels = {
  planned: "Planned",
  in_progress: "In progress",
  blocked: "Blocked",
  completed: "Completed",
  not_planned: "Not planned"
};

const statusOrder = {
  blocked: 0,
  in_progress: 1,
  planned: 2,
  completed: 3,
  not_planned: 4
};

const state = {
  items: [],
  query: "",
  status: "all",
  group: "all",
  requiredOnly: false,
  importantOnly: false,
  sort: "pressure",
  selectedId: null
};

const elements = Object.fromEntries([
  "updated-label",
  "summary-total",
  "summary-progress",
  "summary-blocked",
  "summary-required",
  "search",
  "status-filter",
  "group-filter",
  "sort-order",
  "required-filter",
  "important-filter",
  "reset-filters",
  "roadmap-window-count",
  "inspector-empty",
  "inspector-content",
  "inspector-group",
  "inspector-name",
  "inspector-id",
  "inspector-status",
  "inspector-flags",
  "inspector-pressure",
  "inspector-why",
  "inspector-blocker-section",
  "inspector-blocker",
  "inspector-targets",
  "json-file",
  "roadmap-data",
  "load-error",
  "roadmap-body",
  "empty-state",
  "roadmap-row-template",
  "catalog-window-count",
  "catalog-search-form",
  "catalog-search",
  "catalog-search-time",
  "catalog-result-count",
  "catalog-result-note",
  "catalog-results",
  "catalog-detail-empty",
  "catalog-detail-content",
  "catalog-detail-name",
  "catalog-detail-id",
  "catalog-detail-path",
  "catalog-detail-items",
  "catalog-detail-children",
  "catalog-detail-domain",
  "catalog-detail-link",
  "catalog-row-template",
  "drive-window-count",
  "drive-search-form",
  "drive-search",
  "drive-search-time",
  "drive-result-count",
  "drive-result-note",
  "drive-results",
  "drive-detail-empty",
  "drive-detail-content",
  "drive-detail-label",
  "drive-detail-name",
  "drive-detail-id",
  "drive-detail-path",
  "drive-detail-drive",
  "drive-detail-items",
  "drive-detail-words"
].map(id => [id, document.getElementById(id)]));

const normalize = value => String(value ?? "").toLocaleLowerCase();

const matchesSearch = item => normalize([
  item.id,
  item.name,
  item.group,
  item.status,
  item.why,
  item.blocker,
  ...(item.enables_or_needed_by ?? [])
].join(" ")).includes(state.query);

const compareItems = (left, right) => {
  const nameOrder = left.name.localeCompare(right.name);

  if (state.sort === "name") return nameOrder;
  if (state.sort === "status") return (statusOrder[left.status] - statusOrder[right.status]) || nameOrder;
  if (state.sort === "urgency") return (right.urgency - left.urgency) || (right.priority - left.priority) || nameOrder;
  return (right.priority - left.priority) || (right.urgency - left.urgency) || nameOrder;
};

const visibleItems = () => state.items
  .filter(item => state.status === "all" || item.status === state.status)
  .filter(item => state.group === "all" || item.group === state.group)
  .filter(item => !state.requiredOnly || item.required)
  .filter(item => !state.importantOnly || item.important)
  .filter(matchesSearch)
  .sort(compareItems);

const textNode = (tag, className, text) => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  node.textContent = text;
  return node;
};

const pressureNode = (priority, urgency) => {
  const pressure = document.createElement("div");
  pressure.className = "pressure-pair";
  pressure.setAttribute("aria-label", `Priority ${priority} of 5, urgency ${urgency} of 5`);
  pressure.append(
    textNode("span", `pressure-value pressure-score-${priority}`, String(priority)),
    textNode("span", "pressure-separator", "/"),
    textNode("span", `pressure-value pressure-score-${urgency}`, String(urgency))
  );
  return pressure;
};

const flagNodes = item => {
  const flags = [
    item.required ? textNode("span", "flag flag-required", "Required") : null,
    item.important ? textNode("span", "flag flag-important", "Important") : null
  ].filter(Boolean);

  return flags.length ? flags : [textNode("span", "flag flag-none", "Optional")];
};

const renderItem = item => {
  const row = elements["roadmap-row-template"].content.firstElementChild.cloneNode(true);
  row.dataset.status = item.status;
  row.dataset.itemId = item.id;
  row.setAttribute("aria-selected", String(item.id === state.selectedId));
  row.querySelector(".group-tag").textContent = item.group;
  row.querySelector(".item-name").textContent = item.name;
  row.querySelector(".item-id").textContent = item.id;
  row.addEventListener("click", () => {
    state.selectedId = item.id;
    render();
    activateViewport(viewportNodes.get("inspector"));
  });
  row.addEventListener("keydown", event => {
    if (event.key !== "Enter" && event.key !== " ") return;
    event.preventDefault();
    state.selectedId = item.id;
    render();
    activateViewport(viewportNodes.get("inspector"));
  });

  const status = row.querySelector(".status-chip");
  status.className = `status-chip status-${item.status}`;
  status.textContent = statusLabels[item.status] ?? item.status;

  row.querySelector(".flag-list").append(...flagNodes(item));
  row.querySelector(".pressure-pair").replaceWith(pressureNode(item.priority, item.urgency));
  row.querySelector(".target-count").textContent = `${item.enables_or_needed_by.length} target${item.enables_or_needed_by.length === 1 ? "" : "s"}`;
  return row;
};

const renderInspector = item => {
  elements["inspector-empty"].hidden = Boolean(item);
  elements["inspector-content"].hidden = !item;
  elements["inspector-pressure"].textContent = item ? `P ${item.priority} / U ${item.urgency}` : "";
  if (!item) return;

  elements["inspector-group"].textContent = item.group;
  elements["inspector-name"].textContent = item.name;
  elements["inspector-id"].textContent = item.id;
  elements["inspector-status"].className = `status-chip status-${item.status}`;
  elements["inspector-status"].textContent = statusLabels[item.status] ?? item.status;
  elements["inspector-flags"].replaceChildren(...flagNodes(item));
  elements["inspector-why"].textContent = item.why;
  elements["inspector-blocker-section"].hidden = !item.blocker;
  elements["inspector-blocker"].textContent = item.blocker ?? "";
  elements["inspector-targets"].replaceChildren(...item.enables_or_needed_by.map(value =>
    textNode("li", "", value)
  ));
};

const updateSummary = items => {
  elements["summary-total"].textContent = items.length;
  elements["summary-progress"].textContent = items.filter(item => item.status === "in_progress").length;
  elements["summary-blocked"].textContent = items.filter(item => item.status === "blocked").length;
  elements["summary-required"].textContent = items.filter(item => item.required).length;
};

const updateActiveSummary = () => {
  document.querySelectorAll("[data-summary-filter]").forEach(button => {
    button.classList.toggle("is-active", button.dataset.summaryFilter === state.status);
  });
  document.querySelector("[data-required-filter]").classList.toggle("is-active", state.requiredOnly);
};

const render = () => {
  const items = visibleItems();
  if (!items.some(item => item.id === state.selectedId)) state.selectedId = items[0]?.id ?? null;
  elements["roadmap-body"].replaceChildren(...items.map(renderItem));
  elements["roadmap-window-count"].textContent = items.length;
  elements["empty-state"].hidden = items.length !== 0;
  updateSummary(items);
  updateActiveSummary();
  renderInspector(items.find(item => item.id === state.selectedId));
};

const validateRoadmap = data => {
  if (!data || !Array.isArray(data.items)) throw new Error("roadmap.json has no items array.");
  const allowed = new Set(data.statuses ?? Object.keys(statusLabels));
  const invalid = data.items.find(item =>
    !item.id ||
    !item.name ||
    typeof item.why !== "string" || !item.why.trim() ||
    (item.blocker !== null && (typeof item.blocker !== "string" || !item.blocker.trim())) ||
    (item.status === "blocked") !== Boolean(item.blocker) ||
    !allowed.has(item.status) ||
    !Number.isInteger(item.priority) ||
    !Number.isInteger(item.urgency) ||
    item.priority < 0 || item.priority > 5 ||
    item.urgency < 0 || item.urgency > 5 ||
    !Array.isArray(item.enables_or_needed_by)
  );
  if (invalid) throw new Error(`Invalid roadmap item: ${invalid.id ?? "unknown"}.`);
  return data;
};

const populateGroups = items => {
  const groups = [...new Set(items.map(item => item.group))].sort();
  const options = groups.map(group => {
    const option = document.createElement("option");
    option.value = group;
    option.textContent = group;
    return option;
  });
  elements["group-filter"].replaceChildren(
    Object.assign(document.createElement("option"), { value: "all", textContent: "All groups" }),
    ...options
  );
};

const applyData = rawData => {
  const data = validateRoadmap(rawData);
  state.items = data.items;
  elements["updated-label"].textContent = `Data ${data.updated} · schema ${data.schema_version}`;
  elements["load-error"].hidden = true;
  populateGroups(data.items);
  render();
};

const showLoadError = error => {
  elements["load-error"].hidden = false;
  elements["load-error"].textContent = `${error.message} Use Load JSON and select roadmap.json.`;
  elements["updated-label"].textContent = "JSON not loaded";
};

const loadRoadmapDocument = () => {
  try {
    applyData(JSON.parse(elements["roadmap-data"].textContent));
  } catch (error) {
    showLoadError(error);
  }
};

elements.search.addEventListener("input", event => {
  state.query = normalize(event.target.value.trim());
  render();
});

elements["status-filter"].addEventListener("change", event => {
  state.status = event.target.value;
  render();
});

elements["group-filter"].addEventListener("change", event => {
  state.group = event.target.value;
  render();
});

elements["sort-order"].addEventListener("change", event => {
  state.sort = event.target.value;
  render();
});

elements["required-filter"].addEventListener("change", event => {
  state.requiredOnly = event.target.checked;
  render();
});

elements["important-filter"].addEventListener("change", event => {
  state.importantOnly = event.target.checked;
  render();
});

elements["reset-filters"].addEventListener("click", () => {
  state.query = "";
  state.status = "all";
  state.group = "all";
  state.requiredOnly = false;
  state.importantOnly = false;
  state.sort = "pressure";
  elements.search.value = "";
  elements["status-filter"].value = "all";
  elements["group-filter"].value = "all";
  elements["required-filter"].checked = false;
  elements["important-filter"].checked = false;
  elements["sort-order"].value = "pressure";
  render();
});

document.querySelectorAll("[data-summary-filter]").forEach(button => {
  button.addEventListener("click", () => {
    state.status = button.dataset.summaryFilter;
    elements["status-filter"].value = state.status;
    render();
  });
});

document.querySelector("[data-required-filter]").addEventListener("click", () => {
  state.requiredOnly = !state.requiredOnly;
  elements["required-filter"].checked = state.requiredOnly;
  render();
});

const catalog = globalThis.mercadoLibreCatalog;
const catalogRows = catalog?.rows ?? [];
const catalogNames = catalog?.names ?? [];
const catalogIndices = catalog?.indices ?? [];
const catalogNumber = new Intl.NumberFormat("es-AR");
const catalogDisplayLimit = 250;
let catalogSelectedIndex = null;
if (catalogRows.length && catalog?.index_engine !== "llc_index") {
  throw new Error("The Mercado Libre catalog is not backed by LLC llc_index.");
}

const renderCatalogDetail = index => {
  const row = catalogRows[index];
  elements["catalog-detail-empty"].hidden = Boolean(row);
  elements["catalog-detail-content"].hidden = !row;
  if (!row) return;
  elements["catalog-detail-name"].textContent = row[1];
  elements["catalog-detail-id"].textContent = row[0];
  elements["catalog-detail-path"].textContent = row[2];
  elements["catalog-detail-items"].textContent = catalogNumber.format(row[3]);
  elements["catalog-detail-children"].textContent = catalogNumber.format(row[4]);
  elements["catalog-detail-domain"].textContent = row[6] || "Not assigned";
  elements["catalog-detail-link"].href = row[5];
};

const renderCatalogRow = index => {
  const item = catalogRows[index];
  const row = elements["catalog-row-template"].content.firstElementChild.cloneNode(true);
  row.dataset.catalogIndex = String(index);
  row.setAttribute("aria-selected", String(index === catalogSelectedIndex));
  row.querySelector(".catalog-row-name").textContent = item[1];
  row.querySelector(".catalog-row-id").textContent = item[0];
  row.querySelector(".catalog-row-path").textContent = item[2];
  row.querySelector(".catalog-row-items").textContent = catalogNumber.format(item[3]);
  const select = () => {
    catalogSelectedIndex = index;
    elements["catalog-results"].querySelectorAll("[aria-selected=true]").forEach(node => node.setAttribute("aria-selected", "false"));
    row.setAttribute("aria-selected", "true");
    renderCatalogDetail(index);
  };
  row.addEventListener("click", select);
  row.addEventListener("keydown", event => {
    if (event.key !== "Enter" && event.key !== " ") return;
    event.preventDefault();
    select();
  });
  return row;
};

// Same Obelisco postings consumer used by the Factor Nine profile: union matching words, then render local rows.
const searchCatalog = textToFind => {
  const started = performance.now();
  const wordsToFind = normalize(textToFind).split(/\s+/).filter(Boolean);
  const matches = new Set();
  if (!wordsToFind.length) catalogRows.forEach((_row, index) => matches.add(index));
  else catalogNames.forEach((name, index) => {
    if (wordsToFind.some(word => name.includes(word))) catalogIndices[index].forEach(item => matches.add(item));
  });

  const shown = [];
  catalogRows.some((_row, index) => {
    if (matches.has(index)) shown.push(index);
    return shown.length === catalogDisplayLimit;
  });
  if (!matches.has(catalogSelectedIndex)) catalogSelectedIndex = shown[0] ?? null;
  elements["catalog-results"].replaceChildren(...shown.map(renderCatalogRow));
  elements["catalog-result-count"].textContent = `${catalogNumber.format(matches.size)} match${matches.size === 1 ? "" : "es"}`;
  elements["catalog-result-note"].textContent = matches.size > shown.length ? `showing first ${catalogNumber.format(shown.length)}` : "all shown";
  elements["catalog-search-time"].textContent = `${(performance.now() - started).toFixed(2)} ms · LLC index · zero requests`;
  renderCatalogDetail(catalogSelectedIndex);
};

elements["catalog-search-form"].addEventListener("submit", event => event.preventDefault());
elements["catalog-search"].addEventListener("input", event => searchCatalog(event.target.value));
elements["catalog-window-count"].textContent = catalogNumber.format(catalogRows.length);
searchCatalog("");

const driveTextDecoder = new TextDecoder();
const decodeDriveText = encoded => driveTextDecoder.decode(Uint8Array.from(atob(encoded), character => character.charCodeAt(0)));
const driveRootURLs = new Map([
  ["D:\\", new URL("drive-index/d/index.html", location.href)],
  ["E:\\", new URL("drive-index/e/index.html", location.href)]
]);
const driveContentRootURLs = new Map([
  ["D:\\", new URL("drive-index/content/d/index.html", location.href)],
  ["E:\\", new URL("drive-index/content/e/index.html", location.href)]
]);
const driveShards = new Map();
const driveTerms = new Map();
const driveLeafFolders = new Map();
const drivePendingShards = new Map();
const driveQueuedShards = new Set();
const driveFailedShards = new Set();
const driveLoadQueue = [];
const driveLoadLimit = 16;
const driveDisplayLimit = catalogDisplayLimit;
let driveSelectedItem = null;

const driveShardPath = shardPath => String(shardPath ?? "").split(/[\\/]+/).filter(Boolean).join("/");
const driveShardKey = (label, shardPath, content = false) => `${content ? "content" : "path"}\0${label}\0${driveShardPath(shardPath)}`;
const driveShardURL = (label, shardPath, content = false) => {
  const rootURL = (content ? driveContentRootURLs : driveRootURLs).get(label);
  if (!rootURL || !shardPath) return rootURL;
  const relativeURL = `${driveShardPath(shardPath).split("/").map(encodeURIComponent).join("/")}/index.html`;
  return new URL(relativeURL, rootURL);
};

const pumpDriveShards = () => {
  while (drivePendingShards.size < driveLoadLimit && driveLoadQueue.length) {
    const {label, shardPath, key, content} = driveLoadQueue.shift();
    driveQueuedShards.delete(key);
    if (driveShards.has(key) || drivePendingShards.has(key) || driveFailedShards.has(key)) continue;
    const url = driveShardURL(label, shardPath, content);
    if (!url) continue;
    const iframe = document.createElement("iframe");
    iframe.hidden = true;
    iframe.src = url.href;
    iframe.addEventListener("error", () => {
      drivePendingShards.delete(key);
      driveFailedShards.add(key);
      iframe.remove();
      pumpDriveShards();
      scheduleDriveSearch();
    }, {once: true});
    drivePendingShards.set(key, {iframe, url});
    document.body.append(iframe);
  }
};

const loadDriveShard = (label, shardPath, content = false) => {
  const normalizedPath = driveShardPath(shardPath);
  const key = driveShardKey(label, normalizedPath, content);
  if (driveShards.has(key) || drivePendingShards.has(key) || driveQueuedShards.has(key) || driveFailedShards.has(key)) return;
  driveQueuedShards.add(key);
  driveLoadQueue.push({label, shardPath: normalizedPath, key, content});
  pumpDriveShards();
};

const driveIndexItemText = item => decodeDriveText(item);
const driveRouteShardPath = item => driveShardPath(driveIndexItemText(item).replace(/\.lli$/i, ""));
const driveLeafFolderPath = (label, shardPath) => driveLeafFolders.get(driveShardKey(label, shardPath)) ?? "";

const driveItemData = item => {
  const shard = driveShards.get(item.shard);
  if (!shard.decodedItems.has(item.index)) {
    const bytes = Uint8Array.from(atob(shard.items[item.index]), character => character.charCodeAt(0));
    shard.decodedItems.set(item.index, {
      folder: Boolean(bytes[0] & 0x80),
      name: driveTextDecoder.decode(bytes.subarray(1))
    });
  }
  return shard.decodedItems.get(item.index);
};

const drivePathCompose = (root, shardPath, name) => {
  const separator = root.includes("\\") ? "\\" : "/";
  return [root.replace(/[\\/]+$/, ""), driveShardPath(shardPath).replaceAll("/", separator), name]
    .filter(Boolean)
    .join(separator);
};

const driveItemPath = item => {
  const shard = driveShards.get(item.shard);
  return drivePathCompose(shard.root, shard.content ? shard.path : driveLeafFolderPath(shard.label, shard.path), driveItemData(item).name);
};

const sameDriveItem = (left, right) => left?.shard === right?.shard && left?.index === right?.index;

const renderDriveDetail = item => {
  const shard = item == null ? null : driveShards.get(item.shard);
  elements["drive-detail-empty"].hidden = Boolean(shard);
  elements["drive-detail-content"].hidden = !shard;
  if (!shard) return;
  const path = driveItemPath(item);
  elements["drive-detail-label"].textContent = shard.content ? "Indexed C++ content" : "Indexed path";
  elements["drive-detail-name"].textContent = driveItemData(item).name;
  elements["drive-detail-id"].textContent = shard.content
    ? `${shard.label} · C++ content shard ${shard.path || "\\"}`
    : `${shard.label} · folder shard ${driveLeafFolderPath(shard.label, shard.path) || "\\"}`;
  elements["drive-detail-path"].textContent = path;
  elements["drive-detail-drive"].textContent = shard.label;
  elements["drive-detail-items"].textContent = catalogNumber.format(shard.items.length);
  elements["drive-detail-words"].textContent = catalogNumber.format(shard.names.length);
};

const renderDriveRow = item => {
  const shard = driveShards.get(item.shard);
  const itemData = driveItemData(item);
  const path = driveItemPath(item);
  const row = elements["catalog-row-template"].content.firstElementChild.cloneNode(true);
  row.dataset.driveShard = item.shard;
  row.dataset.driveIndex = String(item.index);
  row.setAttribute("aria-selected", String(sameDriveItem(item, driveSelectedItem)));
  row.querySelector(".catalog-row-name").textContent = itemData.name;
  row.querySelector(".catalog-row-id").textContent = shard.content ? "C++ content" : itemData.folder ? "Folder" : "File";
  row.querySelector(".catalog-row-path").textContent = path;
  row.querySelector(".catalog-row-items").textContent = shard.label;
  const select = () => {
    driveSelectedItem = item;
    elements["drive-results"].querySelectorAll("[aria-selected=true]").forEach(node => node.setAttribute("aria-selected", "false"));
    row.setAttribute("aria-selected", "true");
    renderDriveDetail(item);
  };
  row.addEventListener("click", select);
  row.addEventListener("keydown", event => {
    if (event.key !== "Enter" && event.key !== " ") return;
    event.preventDefault();
    select();
  });
  return row;
};

const searchDrive = textToFind => {
  const started = performance.now();
  const wordsToFind = normalize(textToFind).split(/\s+/).filter(Boolean);
  const shown = [];
  let matchCount = 0;
  const searchableShards = [];
  if (!wordsToFind.length) {
    driveShards.forEach((shard, shardKey) => {
      if (!shard.content && shard.level === 0) searchableShards.push(shardKey);
    });
  }
  else {
    const candidateShards = new Set();
    driveTerms.forEach((shardKeys, name) => {
      if (wordsToFind.some(word => name.includes(word))) shardKeys.forEach(shardKey => candidateShards.add(shardKey));
    });
    candidateShards.forEach(shardKey => searchableShards.push(shardKey));
  }
  searchableShards.forEach(shardKey => {
    const shard = driveShards.get(shardKey);
    const matches = new Set();
    if (!wordsToFind.length) shard.items.forEach((_item, itemIndex) => matches.add(itemIndex));
    else shard.names.forEach((name, wordIndex) => {
      if (wordsToFind.some(word => name.includes(word))) shard.indices[wordIndex].forEach(itemIndex => matches.add(itemIndex));
    });
    matchCount += matches.size;
    matches.forEach(itemIndex => {
      const item = {shard: shardKey, index: itemIndex};
      if (shown.length < driveDisplayLimit) shown.push(item);
    });
  });

  if (!shown.some(item => sameDriveItem(item, driveSelectedItem))) driveSelectedItem = shown[0] ?? null;
  elements["drive-results"].replaceChildren(...shown.map(renderDriveRow));
  elements["drive-result-count"].textContent = `${catalogNumber.format(matchCount)} match${matchCount === 1 ? "" : "es"}`;
  const waiting = drivePendingShards.size + driveLoadQueue.length;
  elements["drive-result-note"].textContent = waiting
    ? `${catalogNumber.format(waiting)} index file${waiting === 1 ? "" : "s"} loading`
    : driveFailedShards.size
      ? `${catalogNumber.format(driveFailedShards.size)} index file${driveFailedShards.size === 1 ? "" : "s"} failed`
      : matchCount > shown.length ? `showing first ${catalogNumber.format(shown.length)}` : "all indices loaded";
  elements["drive-search-time"].textContent = driveShards.size
    ? `${(performance.now() - started).toFixed(2)} ms · ${catalogNumber.format(driveShards.size)} LLC indices · ${catalogNumber.format(driveTerms.size)} unified terms`
    : "loading LLC index roots";
  elements["drive-window-count"].textContent = catalogNumber.format([...driveShards.values()].reduce((count, shard) => count + (!shard.content && shard.level === 0 ? shard.items.length : 0), 0));
  renderDriveDetail(driveSelectedItem);
};

const scheduleDriveSearch = () => {
  if (drivePendingShards.size || driveLoadQueue.length) return;
  searchDrive(elements["drive-search"].value);
};

window.addEventListener("message", event => {
  const payload = event.data;
  if (!payload || payload.type !== "llc-drive-index-shard" || payload.schema_version !== 5 || payload.index_engine !== "llc_index") return;
  const content = payload.content === true;
  const label = decodeDriveText(payload.label);
  const shardPath = driveShardPath(decodeDriveText(payload.shard));
  const key = driveShardKey(label, shardPath, content);
  const pending = drivePendingShards.get(key);
  if (!pending || event.source !== pending.iframe.contentWindow) return;
  const shardPayloads = payload.level === 1 && Array.isArray(payload.leaves) ? [payload, ...payload.leaves] : [payload];
  shardPayloads.forEach((shardPayload, payloadIndex) => {
    const bundledLabel = decodeDriveText(shardPayload.label);
    const bundledPath = driveShardPath(decodeDriveText(shardPayload.shard));
    const bundledContent = shardPayload.content === true;
    const bundledKey = driveShardKey(bundledLabel, bundledPath, bundledContent);
    const rootShard = driveShards.get(driveShardKey(bundledLabel, "", bundledContent));
    driveShards.set(bundledKey, {
      schemaVersion: shardPayload.schema_version,
      engine: shardPayload.index_engine,
      label: bundledLabel,
      path: bundledPath,
      root: decodeDriveText(shardPayload.root) || rootShard?.root || bundledLabel,
      level: shardPayload.level,
      content: bundledContent,
      items: shardPayload.items,
      names: shardPayload.names.map(decodeDriveText),
      indices: shardPayload.indices,
      decodedItems: new Map()
    });
    if (bundledContent || shardPayload.level === 0) {
      driveShards.get(bundledKey).names.forEach(name => {
        const shardKeys = driveTerms.get(name);
        if (shardKeys) shardKeys.push(bundledKey);
        else driveTerms.set(name, [bundledKey]);
      });
    }
    if (!bundledContent && payloadIndex)
      driveLeafFolders.set(bundledKey, driveIndexItemText(payload.items[payloadIndex - 1]));
  });
  drivePendingShards.delete(key);
  pending.iframe.remove();
  if (content) {
    const shard = driveShards.get(key);
    shard.items.forEach((_item, itemIndex) => {
      const child = driveItemData({shard: key, index: itemIndex});
      if (child.folder) loadDriveShard(label, [shardPath, child.name].filter(Boolean).join("/"), true);
    });
  }
  else if (payload.level === 2) payload.items.forEach(item => loadDriveShard(label, driveRouteShardPath(item)));
  pumpDriveShards();
  scheduleDriveSearch();
});

elements["drive-search-form"].addEventListener("submit", event => event.preventDefault());
elements["drive-search"].addEventListener("input", event => searchDrive(event.target.value));
driveRootURLs.forEach((_url, label) => loadDriveShard(label, ""));
driveContentRootURLs.forEach((_url, label) => loadDriveShard(label, "", true));
searchDrive("");

const desktop = document.querySelector(".sgui-workspace");
const viewportNodes = new Map([...document.querySelectorAll(".sgui-window")].map(node => [node.dataset.windowId, node]));
let viewportZ = 20;

const updateViewportBar = () => {
  document.querySelectorAll("[data-taskbar-window]").forEach(button => {
    const viewport = viewportNodes.get(button.dataset.taskbarWindow);
    button.classList.toggle("is-active", viewport?.classList.contains("is-active"));
    button.classList.toggle("is-minimized", viewport?.classList.contains("is-minimized"));
    button.classList.toggle("is-closed", viewport?.classList.contains("is-closed"));
  });
};

const activateViewport = viewport => {
  if (!viewport || viewport.classList.contains("is-closed")) return;
  document.querySelectorAll(".sgui-window.is-active").forEach(node => node.classList.remove("is-active"));
  viewport.classList.add("is-active");
  viewport.style.zIndex = String(++viewportZ);
  updateViewportBar();
};

const setViewportMaximized = (viewport, maximized) => {
  viewport.classList.remove("is-minimized", "is-closed");
  viewport.classList.toggle("is-maximized", maximized);
  const button = viewport.querySelector('[data-window-command="maximize"]');
  button.textContent = maximized ? "❐" : "□";
  button.title = `${maximized ? "Restore" : "Maximize"} ${viewport.dataset.windowTitle}`;
  button.setAttribute("aria-label", button.title);
  activateViewport(viewport);
};

viewportNodes.forEach(viewport => {
  const titlebar = viewport.querySelector(".window-titlebar");

  viewport.addEventListener("pointerdown", () => activateViewport(viewport));

  titlebar.addEventListener("dblclick", event => {
    if (event.target.closest("button")) return;
    setViewportMaximized(viewport, !viewport.classList.contains("is-maximized"));
  });

  titlebar.addEventListener("pointerdown", event => {
    if (event.button !== 0 || event.target.closest("button") || viewport.classList.contains("is-maximized")) return;
    activateViewport(viewport);
    const desktopBounds = desktop.getBoundingClientRect();
    const viewportBounds = viewport.getBoundingClientRect();
    const start = {
      pointerX: event.clientX,
      pointerY: event.clientY,
      left: viewportBounds.left - desktopBounds.left,
      top: viewportBounds.top - desktopBounds.top
    };

    titlebar.setPointerCapture(event.pointerId);
    const move = moveEvent => {
      const minimumVisible = Math.min(140, viewportBounds.width);
      const left = Math.max(-viewportBounds.width + minimumVisible, Math.min(desktop.clientWidth - minimumVisible, start.left + moveEvent.clientX - start.pointerX));
      const top = Math.max(0, Math.min(desktop.clientHeight - 30, start.top + moveEvent.clientY - start.pointerY));
      viewport.style.left = `${Math.round(left)}px`;
      viewport.style.top = `${Math.round(top)}px`;
      viewport.style.right = "auto";
      viewport.style.bottom = "auto";
    };
    const finish = finishEvent => {
      titlebar.removeEventListener("pointermove", move);
      titlebar.removeEventListener("pointerup", finish);
      titlebar.removeEventListener("pointercancel", finish);
      if (titlebar.hasPointerCapture(finishEvent.pointerId)) titlebar.releasePointerCapture(finishEvent.pointerId);
    };
    titlebar.addEventListener("pointermove", move);
    titlebar.addEventListener("pointerup", finish);
    titlebar.addEventListener("pointercancel", finish);
    event.preventDefault();
  });

  viewport.querySelectorAll("[data-window-command]").forEach(button => {
    button.addEventListener("click", () => {
      const command = button.dataset.windowCommand;
      if (command === "maximize") {
        setViewportMaximized(viewport, !viewport.classList.contains("is-maximized"));
        return;
      }
      if (command === "minimize") {
        viewport.classList.remove("is-maximized");
        viewport.classList.toggle("is-minimized");
        activateViewport(viewport);
        updateViewportBar();
        return;
      }
      viewport.classList.add("is-closed");
      viewport.classList.remove("is-active", "is-minimized", "is-maximized");
      updateViewportBar();
    });
  });
});

document.querySelectorAll("[data-taskbar-window]").forEach(button => {
  button.addEventListener("click", () => {
    const viewport = viewportNodes.get(button.dataset.taskbarWindow);
    if (viewport.classList.contains("is-closed") || viewport.classList.contains("is-minimized")) {
      viewport.classList.remove("is-closed", "is-minimized");
      activateViewport(viewport);
      return;
    }
    if (viewport.classList.contains("is-active")) {
      viewport.classList.add("is-minimized");
      viewport.classList.remove("is-maximized", "is-active");
      updateViewportBar();
      return;
    }
    activateViewport(viewport);
  });
});

activateViewport(viewportNodes.get("drive"));

elements["json-file"].addEventListener("change", event => {
  const [file] = event.target.files;
  if (!file) return;
  file.text()
    .then(JSON.parse)
    .then(applyData)
    .catch(showLoadError);
});

loadRoadmapDocument();
