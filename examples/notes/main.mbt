///|
/// Note-taking app example: a small wiki vault rendered
/// with moonmark alone — front matter for metadata,
/// `render_wiki` for wikilinks + heading ids, the
/// note-graph API for backlinks / broken links / orphans /
/// tag index, ranked search, and block-level incremental
/// rendering for the editor preview.
///
/// Run: `moon run examples/notes`

///|
/// The vault: (title, markdown with front matter).
let vault : Array[(String, String)] = [
  (
    "MoonBit",
    "---\ntitle: MoonBit\ntags: [language]\n---\n" +
    "# MoonBit\n\nA language for [[WebAssembly]] tooling. #language\n\n" +
    "See [[moonmark]] for a parser written in it.\n",
  ),
  (
    "moonmark",
    "---\ntitle: moonmark\n---\n" +
    "# moonmark\n\nMarkdown + config parsing in [[MoonBit]]. #language #parser\n\n" +
    "Renders [[WebAssembly#Wasm-GC]] demos and audits YAML.\n",
  ),
  (
    "WebAssembly", "# WebAssembly\n\n## Wasm-GC\n\nManaged objects in the browser. #runtime\n",
  ),
  ("Scratch", "Loose thoughts, linked from nowhere yet.\n"),
]

///|
fn main {
  // Strip front matter, keep (title, body) notes.
  let notes : Array[(String, String)] = []
  for (title, raw) in vault {
    let (_, body) = @lib.extract_front_matter(raw)
    notes.push((title, body))
  }
  println("== notes ==")
  for (title, body) in notes {
    println("- " + title + "  tags: " + @lib.extract_tags(body).join(", "))
  }
  println("\n== backlinks ==")
  for (title, _) in notes {
    let back = @lib.note_backlinks(notes, title)
    let shown = if back.length() == 0 { "(none)" } else { back.join(", ") }
    println(title + " <- " + shown)
  }
  println("\n== broken links / orphans ==")
  for edge in @lib.note_broken_links(notes) {
    println("broken: " + edge.from_title + " -> [[" + edge.to_title + "]]")
  }
  println("orphans: " + @lib.note_orphans(notes).join(", "))
  println("\n== tag index ==")
  for (tag, titles) in @lib.note_tag_index(notes) {
    println("#" + tag + ": " + titles.join(", "))
  }
  println("\n== search: moonbit ==")
  for hit in @lib.search_notes(notes, "moonbit") {
    println(hit.title + " (score " + hit.score.to_string() + ") " + hit.snippet)
  }
  println("\n== rendered note (wikilinks + heading ids) ==")
  println(@lib.render_wiki(notes[1].1))
  println("== incremental editor preview ==")
  let doc = @lib.incremental_new()
  let v1 = "# Draft\n\nFirst paragraph.\n\nSecond paragraph.\n"
  ignore(@lib.incremental_render(doc, v1))
  let v2 = "# Draft\n\nFirst paragraph, edited.\n\nSecond paragraph.\n"
  ignore(@lib.incremental_render(doc, v2))
  let (hits, misses, fell_back) = @lib.incremental_stats(doc)
  println(
    "edit re-render: " +
    hits.to_string() +
    " blocks reused, " +
    misses.to_string() +
    " re-rendered, fallback=" +
    fell_back.to_string(),
  )
}
