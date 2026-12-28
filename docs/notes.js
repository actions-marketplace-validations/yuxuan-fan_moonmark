// moonmark notes app: the page owns storage (localStorage)
// and the DOM; rendering, wikilinks, backlinks, tags and
// search all come from the MoonBit engine (moonmark_notes).
import { moonmark_notes } from "./engine.js?v=20261228b";

const STORAGE_KEY = "moonmark-notes-v1";
const SEED = [
  ["MoonBit", "---\ntitle: MoonBit\ntags: [language]\n---\n# MoonBit\n\n一门为 [[WebAssembly]] 工具链设计的语言。#language\n\n用它写的解析器见 [[moonmark]]。\n"],
  ["moonmark", "---\ntitle: moonmark\n---\n# moonmark\n\n用 [[MoonBit]] 写的 Markdown + 配置解析工具集。#language #parser\n\n渲染 [[WebAssembly#Wasm-GC]] 演示，也审计 YAML 配置。\n"],
  ["WebAssembly", "# WebAssembly\n\n## Wasm-GC\n\n浏览器里的托管对象，moonmark 演示页的主引擎。#runtime\n"],
  ["随手记", "还没被任何笔记链接的想法，先放这里。\n"],
];

const $ = (id) => document.getElementById(id);
let vault = load();
let current = vault[0]?.[0] ?? "";
let graph = null;

function load() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed) && parsed.length) return parsed;
    }
  } catch { /* fall through to seed */ }
  return structuredClone(SEED);
}

function save() {
  localStorage.setItem(STORAGE_KEY, JSON.stringify(vault));
}

function slug(title) {
  return title.toLowerCase().replace(/[^a-z0-9\u4e00-\u9fff]+/g, "-").replace(/^-|-$/g, "");
}

function refresh() {
  const query = $("search").value.trim();
  graph = JSON.parse(moonmark_notes(JSON.stringify(vault), query));
  renderList(query);
  renderCurrent();
  renderGraphMeta();
}

function renderList(query) {
  const list = $("note-list");
  list.innerHTML = "";
  const titles = query
    ? graph.search.map((hit) => hit.title)
    : vault.map(([title]) => title);
  if (!titles.length) {
    list.innerHTML = '<li class="hint">没有匹配的笔记。</li>';
    return;
  }
  for (const title of titles) {
    const li = document.createElement("li");
    const btn = document.createElement("button");
    btn.type = "button";
    btn.textContent = title;
    btn.setAttribute("aria-current", String(title === current));
    btn.addEventListener("click", () => { current = title; refresh(); });
    li.appendChild(btn);
    list.appendChild(li);
  }
}

function renderCurrent() {
  const note = graph.notes.find((n) => n.title === current) ?? graph.notes[0];
  if (!note) return;
  current = note.title;
  const entry = vault.find(([title]) => title === current);
  if (document.activeElement !== $("title")) $("title").value = current;
  if (document.activeElement !== $("body")) $("body").value = entry[1];
  $("preview").innerHTML = note.html;
  const chips = (items, empty) => items.length
    ? items.map((x) => `<span class="chip">${escapeHtml(x)}</span>`).join("")
    : `<span class="hint">${empty}</span>`;
  $("note-meta").innerHTML =
    `<h3>标签</h3>${chips(note.tags.map((t) => "#" + t), "无")}` +
    `<h3>反链（谁链接到这里）</h3>${chips(note.backlinks, "还没有笔记链接到这里")}`;
}

function renderGraphMeta() {
  const broken = graph.broken.length
    ? graph.broken.map((e) =>
        `<div class="broken">${escapeHtml(e.from)} → [[${escapeHtml(e.to)}]]</div>`).join("")
    : '<span class="hint">无</span>';
  const tags = graph.tag_index.length
    ? graph.tag_index.map((t) =>
        `<span class="chip">#${escapeHtml(t.tag)} · ${t.titles.length}</span>`).join("")
    : '<span class="hint">无</span>';
  $("graph-meta").innerHTML =
    `<h3>断链</h3>${broken}` +
    `<h3>孤儿笔记</h3>${graph.orphans.length
      ? graph.orphans.map((t) => `<span class="chip">${escapeHtml(t)}</span>`).join("")
      : '<span class="hint">无</span>'}` +
    `<h3>全部标签</h3>${tags}`;
}

function escapeHtml(s) {
  return s.replace(/[&<>"']/g, (c) =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

$("body").addEventListener("input", () => {
  const entry = vault.find(([title]) => title === current);
  if (entry) { entry[1] = $("body").value; save(); refresh(); }
});
$("title").addEventListener("change", () => {
  const next = $("title").value.trim();
  const entry = vault.find(([title]) => title === current);
  if (!next || !entry || vault.some(([t]) => t === next && t !== current)) {
    $("title").value = current;
    return;
  }
  entry[0] = next;
  current = next;
  save();
  refresh();
});
$("search").addEventListener("input", refresh);
$("new-note").addEventListener("click", () => {
  let title = "未命名笔记";
  for (let i = 2; vault.some(([t]) => t === title); i++) title = `未命名笔记 ${i}`;
  vault.push([title, `# ${title}\n\n`]);
  current = title;
  save();
  refresh();
  $("body").focus();
});
$("delete-note").addEventListener("click", () => {
  if (vault.length <= 1) return;
  vault = vault.filter(([title]) => title !== current);
  current = vault[0][0];
  save();
  refresh();
});
$("preview").addEventListener("click", (event) => {
  const link = event.target.closest("a");
  if (!link) return;
  const href = link.getAttribute("href") ?? "";
  if (!href.endsWith(".html") && !href.includes(".html#")) return;
  event.preventDefault();
  const target = vault.find(([title]) => slug(title) === href.split(".html")[0]);
  if (target) { current = target[0]; refresh(); }
});

function download(name, text, type) {
  const url = URL.createObjectURL(new Blob([text], { type }));
  const a = document.createElement("a");
  a.href = url; a.download = name; a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
$("export-note").addEventListener("click", () => {
  const entry = vault.find(([title]) => title === current);
  if (entry) download(`${slug(entry[0]) || "note"}.md`, entry[1], "text/markdown");
});
$("export-all").addEventListener("click", () => {
  download("moonmark-notes.json",
    JSON.stringify(vault.map(([title, body]) => ({ title, body })), null, 2),
    "application/json");
});
$("restore-seed").addEventListener("click", () => {
  if (!confirm("恢复预置示例笔记？当前全部笔记将被替换，建议先导出备份。")) return;
  vault = structuredClone(SEED);
  current = vault[0][0];
  save(); refresh();
});

$("status").textContent = "引擎就绪（MoonBit 本地计算）。笔记只保存在此浏览器 localStorage，不上传；清浏览器数据会丢失，请用导出备份。";
refresh();
