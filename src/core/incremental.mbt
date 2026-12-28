///|
/// Block-level incremental rendering for editors: keep a
/// document's top-level blocks cached by source text, so
/// re-rendering after a small edit only re-renders the
/// blocks that changed. Unchanged blocks are reused
/// verbatim from the cache.
///
/// How it works: the document is split into chunks at
/// blank lines (fenced code blocks are kept whole), each
/// chunk is rendered once and cached by its exact source,
/// and the page HTML is the concatenation of chunk HTML.
/// `incremental_stats` reports cache hits/misses of the
/// last render, so an editor can prove the reuse.
///
/// Honest boundary: chunk-wise rendering equals whole-
/// document rendering only when blocks do not interact
/// across blank lines. Link reference definitions,
/// footnote definitions, and loose lists spanning blank
/// lines do interact, so when the document contains any
/// of those signals the renderer falls back to a full
/// render (correct, just not incremental) and reports
/// `fallback: true` in the stats. Heading-id/wikilink
/// rendering is not used here; chunks render with the
/// given `Options` (GFM by default).

///|
/// An incremental document renderer with its block cache.
pub(all) struct IncrementalDoc {
  opts : Options
  cache : Map[String, String]
  mut hits : Int32
  mut misses : Int32
  mut fallback : Bool
}

///|
/// Create an incremental renderer (GFM options).
pub fn incremental_new() -> IncrementalDoc {
  incremental_new_with_options(gfm_options())
}

///|
/// Create an incremental renderer with explicit options.
pub fn incremental_new_with_options(opts : Options) -> IncrementalDoc {
  IncrementalDoc::{ opts, cache: Map([]), hits: 0, misses: 0, fallback: false, }
}

///|
/// (hits, misses, fallback) for the most recent render.
pub fn incremental_stats(doc : IncrementalDoc) -> (Int32, Int32, Bool) {
  (doc.hits, doc.misses, doc.fallback)
}

///|
fn incremental_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let mut cur : Array[Char] = []
  for c in s.to_array() {
    if c == '\n' {
      out.push(String::from_array(cur))
      cur = []
    } else {
      cur.push(c)
    }
  }
  out.push(String::from_array(cur))
  out
}

///|
/// Split into blank-line-separated chunks, keeping fenced
/// code blocks (``` / ~~~) whole even across blank lines.
fn incremental_chunks(input : String) -> Array[String] {
  let lines = incremental_split_lines(input)
  let chunks : Array[String] = []
  let current : Array[String] = []
  let mut in_fence = false
  fn flush(chunks : Array[String], current : Array[String]) -> Unit {
    if current.length() > 0 {
      let mut text = ""
      for i, line in current {
        if i > 0 {
          text = text + "\n"
        }
        text = text + line
      }
      if wiki_trim(text) != "" {
        chunks.push(text)
      }
      current.clear()
    }
  }
  for line in lines {
    let t = wiki_trim(line)
    if t.has_prefix("```") || t.has_prefix("~~~") {
      in_fence = !in_fence
      current.push(line)
    } else if !in_fence && t == "" {
      flush(chunks, current)
    } else {
      current.push(line)
    }
  }
  flush(chunks, current)
  chunks
}

///|
/// True when chunk-wise rendering could differ from a
/// whole-document render: footnote definitions/references,
/// link reference definitions, or list items separated by
/// blank lines (a loose list is one block, not many).
fn incremental_needs_fallback(input : String) -> Bool {
  if input.contains("[^") {
    return true
  }
  let mut saw_list_item = false
  let mut blank_after_list = false
  for line in incremental_split_lines(input) {
    let t = wiki_trim(line)
    // Link reference definition: [label]: destination
    if t.has_prefix("[") && t.contains("]:") {
      return true
    }
    let is_item = t.has_prefix("- ") || t.has_prefix("* ") || t.has_prefix("+ ")
    if is_item {
      if blank_after_list {
        return true
      }
      saw_list_item = true
    } else if t == "" && saw_list_item {
      blank_after_list = true
    } else if t != "" {
      saw_list_item = false
      blank_after_list = false
    }
  }
  false
}

///|
/// Render `input`, reusing cached HTML for unchanged
/// blocks. See the module docs for the fallback rule.
pub fn incremental_render(doc : IncrementalDoc, input : String) -> String {
  doc.hits = 0
  doc.misses = 0
  doc.fallback = incremental_needs_fallback(input)
  if doc.fallback {
    doc.misses = 1
    return render_with_options(input, doc.opts)
  }
  let mut html = ""
  for chunk in incremental_chunks(input) {
    match doc.cache.get(chunk) {
      Some(cached) => {
        doc.hits += 1
        html = html + cached
      }
      None => {
        doc.misses += 1
        let rendered = render_with_options(chunk, doc.opts)
        doc.cache[chunk] = rendered
        html = html + rendered
      }
    }
  }
  html
}
