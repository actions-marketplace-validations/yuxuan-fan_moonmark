///|
/// Note-graph primitives for wiki / note-taking corpora:
/// wikilink extraction, `#tag` extraction, backlinks,
/// broken-link and orphan detection, and ranked search
/// across a set of notes. This is the layer a note app
/// needs on top of `render_wiki` (wikilinks + heading ids)
/// and front-matter parsing — the pieces a plain Markdown
/// parser does not give you.
///
/// A note is a `(title, markdown)` pair. Titles are matched
/// case-insensitively after trimming, and also by slug, so
/// `[[My Note]]`, `[[my note]]` and `[[my-note]]` all
/// resolve to the note titled "My Note".
///
/// Fenced code blocks and inline code spans are skipped
/// when extracting links and tags, so examples in code do
/// not create phantom graph edges.

///|
/// One wikilink occurrence: target `page` ("" for a
/// same-page `[[#Section]]` link), `section`, display
/// `label` ("" when absent), and 1-based `line`.
pub(all) struct WikiLink {
  page : String
  section : String
  label : String
  line : Int32
}

///|
/// A resolved edge between two notes, by title.
pub(all) struct NoteEdge {
  from_title : String
  to_title : String
}

///|
/// One ranked search hit.
pub(all) struct NoteHit {
  title : String
  score : Int32
  snippet : String
}

///|
fn notes_split_on(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let mut cur : Array[Char] = []
  for c in s.to_array() {
    if c == sep {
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
fn notes_split_lines(s : String) -> Array[String] {
  notes_split_on(s, '\n')
}

///|
fn notes_lower(s : String) -> String {
  let chars = s.to_array()
  let out : Array[Char] = []
  for c in chars {
    out.push(c.to_ascii_lowercase())
  }
  String::from_array(out)
}

///|
fn notes_trim(s : String) -> String {
  wiki_trim(s)
}

///|
/// Lines of `input` with fenced-code content blanked out
/// (line count and numbering preserved).
fn notes_visible_lines(input : String) -> Array[String] {
  let lines = notes_split_lines(input)
  let out : Array[String] = []
  let mut in_fence = false
  for line in lines {
    let t = notes_trim(line)
    if t.has_prefix("```") || t.has_prefix("~~~") {
      in_fence = !in_fence
      out.push("")
    } else if in_fence {
      out.push("")
    } else {
      out.push(line)
    }
  }
  out
}

///|
/// Remove inline code spans (`...`) from a line.
fn notes_strip_code_spans(line : String) -> String {
  let chars = line.to_array()
  let out : Array[Char] = []
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '`' {
      // Skip to the closing backtick run of the same length.
      let mut j = i
      while j < chars.length() && chars[j] == '`' {
        j += 1
      }
      let run = j - i
      let mut k = j
      let mut closed = -1
      while k < chars.length() && closed < 0 {
        if chars[k] == '`' {
          let mut m = k
          while m < chars.length() && chars[m] == '`' {
            m += 1
          }
          if m - k == run {
            closed = m
          } else {
            k = m
          }
        } else {
          k += 1
        }
      }
      if closed >= 0 {
        i = closed
      } else {
        // Unclosed: literal backticks.
        for _ in 0..<run {
          out.push('`')
        }
        i = j
      }
    } else {
      out.push(chars[i])
      i += 1
    }
  }
  String::from_array(out)
}

///|
/// Every wikilink in `input`, in document order. Embeds
/// (`![[...]]`) are reported too, with the same target —
/// for graph purposes an embed is still an edge.
pub fn extract_wikilinks(input : String) -> Array[WikiLink] {
  let out : Array[WikiLink] = []
  let lines = notes_visible_lines(input)
  for idx, raw in lines {
    let line = notes_strip_code_spans(raw)
    let chars = line.to_array()
    let mut i = 0
    while i + 1 < chars.length() {
      if chars[i] == '[' && chars[i + 1] == '[' {
        let mut j = i + 2
        let mut end = -1
        while j + 1 < chars.length() && end < 0 {
          if chars[j] == ']' && chars[j + 1] == ']' {
            end = j
          } else {
            j += 1
          }
        }
        if end < 0 {
          break
        }
        let inner = String::from_array(chars[i + 2:end])
        match wikilink_parts(inner) {
          Some((page, section, label)) =>
            out.push(WikiLink::{ page, section, label, line: idx + 1, })
          None => ()
        }
        i = end + 2
      } else {
        i += 1
      }
    }
  }
  out
}

///|
/// Split wikilink inner text into (page, section, label).
fn wikilink_parts(inner : String) -> (String, String, String)? {
  let chars = inner.to_array()
  let mut pipe = -1
  for i, c in chars {
    if c == '|' && pipe < 0 {
      pipe = i
    }
  }
  let target = notes_trim(
    if pipe < 0 {
      inner
    } else {
      String::from_array(chars[:pipe])
    },
  )
  let label = if pipe < 0 {
    ""
  } else {
    notes_trim(String::from_array(chars[pipe + 1:]))
  }
  let tchars = target.to_array()
  let mut hash = -1
  for i, c in tchars {
    if c == '#' && hash < 0 {
      hash = i
    }
  }
  let page = notes_trim(
    if hash < 0 {
      target
    } else {
      String::from_array(tchars[:hash])
    },
  )
  let section = notes_trim(
    if hash < 0 {
      ""
    } else {
      String::from_array(tchars[hash + 1:])
    },
  )
  if page == "" && section == "" {
    None
  } else {
    Some((page, section, label))
  }
}

///|
fn notes_is_tag_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '-' ||
  c == '/' ||
  c.to_int() > 127
}

///|
/// Every `#tag` in `input`, deduplicated, lowercased,
/// without the `#`, in first-appearance order. Headings
/// (`# Title`), hex colours in code, and URL fragments do
/// not count: a tag must start at a word boundary, contain
/// a letter or underscore, and not be all digits.
pub fn extract_tags(input : String) -> Array[String] {
  let out : Array[String] = []
  let seen = Map([])
  for raw in notes_visible_lines(input) {
    let line = notes_strip_code_spans(raw)
    let chars = line.to_array()
    let mut i = 0
    while i < chars.length() {
      let boundary = i == 0 ||
        chars[i - 1] == ' ' ||
        chars[i - 1] == '\t' ||
        chars[i - 1] == '(' ||
        chars[i - 1] == ','
      if chars[i] == '#' && boundary && i + 1 < chars.length() {
        let mut j = i + 1
        while j < chars.length() && notes_is_tag_char(chars[j]) {
          j += 1
        }
        if j > i + 1 {
          let tag = notes_lower(String::from_array(chars[i + 1:j]))
          let mut has_letter = false
          for c in tag.to_array() {
            if (c >= 'a' && c <= 'z') || c == '_' || c.to_int() > 127 {
              has_letter = true
            }
          }
          // A heading line is "# Title": '#' then space, so
          // it never reaches here; "#123" is not a tag.
          if has_letter && !seen.contains(tag) {
            seen[tag] = true
            out.push(tag)
          }
          i = j
          continue
        }
      }
      i += 1
    }
  }
  out
}

///|
/// Resolve a wikilink page name against note titles
/// (case-insensitive, slug-insensitive). Returns the
/// canonical title or "".
fn notes_resolve(titles : Array[String], page : String) -> String {
  let want = notes_lower(notes_trim(page))
  let want_slug = slugify(page)
  for title in titles {
    if notes_lower(notes_trim(title)) == want || slugify(title) == want_slug {
      return title
    }
  }
  ""
}

///|
/// All resolved edges between notes (deduplicated,
/// self-links excluded).
pub fn note_edges(notes : Array[(String, String)]) -> Array[NoteEdge] {
  let titles : Array[String] = []
  for (title, _) in notes {
    titles.push(title)
  }
  let out : Array[NoteEdge] = []
  let seen = Map([])
  for (title, body) in notes {
    for link in extract_wikilinks(body) {
      if link.page == "" {
        continue
      }
      let target = notes_resolve(titles, link.page)
      if target == "" || target == title {
        continue
      }
      let key = title + "\u{1}" + target
      if !seen.contains(key) {
        seen[key] = true
        out.push(NoteEdge::{ from_title: title, to_title: target, })
      }
    }
  }
  out
}

///|
/// Titles of notes that link to `title` (backlinks).
pub fn note_backlinks(
  notes : Array[(String, String)],
  title : String,
) -> Array[String] {
  let out : Array[String] = []
  for edge in note_edges(notes) {
    if edge.to_title == title {
      out.push(edge.from_title)
    }
  }
  out
}

///|
/// Wikilink targets that resolve to no note: the broken
/// links a note app should surface (deduplicated by
/// source note + target as written).
pub fn note_broken_links(notes : Array[(String, String)]) -> Array[NoteEdge] {
  let titles : Array[String] = []
  for (title, _) in notes {
    titles.push(title)
  }
  let out : Array[NoteEdge] = []
  let seen = Map([])
  for (title, body) in notes {
    for link in extract_wikilinks(body) {
      if link.page == "" {
        continue
      }
      if notes_resolve(titles, link.page) == "" {
        let key = title + "\u{1}" + notes_lower(link.page)
        if !seen.contains(key) {
          seen[key] = true
          out.push(NoteEdge::{ from_title: title, to_title: link.page, })
        }
      }
    }
  }
  out
}

///|
/// Notes with no incoming and no outgoing resolved links.
pub fn note_orphans(notes : Array[(String, String)]) -> Array[String] {
  let linked = Map([])
  for edge in note_edges(notes) {
    linked[edge.from_title] = true
    linked[edge.to_title] = true
  }
  let out : Array[String] = []
  for (title, _) in notes {
    if !linked.contains(title) {
      out.push(title)
    }
  }
  out
}

///|
/// Tag → note titles carrying it, as (tag, titles) pairs
/// sorted by tag.
pub fn note_tag_index(
  notes : Array[(String, String)],
) -> Array[(String, Array[String])] {
  let index : Map[String, Array[String]] = Map([])
  for (title, body) in notes {
    for tag in extract_tags(body) {
      match index.get(tag) {
        Some(titles) => titles.push(title)
        None => index[tag] = [title]
      }
    }
  }
  let tags : Array[String] = []
  for tag, _ in index {
    tags.push(tag)
  }
  tags.sort_by(@internal.compare_strings_lex)
  let out : Array[(String, Array[String])] = []
  for tag in tags {
    match index.get(tag) {
      Some(titles) => out.push((tag, titles))
      None => ()
    }
  }
  out
}

///|
fn notes_count_occurrences(haystack : String, needle : String) -> Int32 {
  if needle == "" {
    return 0
  }
  let h = haystack.to_array()
  let n = needle.to_array()
  let mut count = 0
  let mut i = 0
  while i + n.length() <= h.length() {
    let mut ok = true
    for k in 0..<n.length() {
      if h[i + k] != n[k] {
        ok = false
        break
      }
    }
    if ok {
      count += 1
      i += n.length()
    } else {
      i += 1
    }
  }
  count
}

///|
/// Ranked full-text search across notes: title matches
/// weigh most, then tags, then body occurrences. Matching
/// is case-insensitive substring; every whitespace-
/// separated query term must appear somewhere in the note.
/// Hits are sorted by score, descending.
pub fn search_notes(
  notes : Array[(String, String)],
  query : String,
) -> Array[NoteHit] {
  let terms : Array[String] = []
  for part in notes_split_on(notes_lower(query), ' ') {
    let t = notes_trim(part)
    if t != "" {
      terms.push(t)
    }
  }
  if terms.length() == 0 {
    return []
  }
  let hits : Array[NoteHit] = []
  for (title, body) in notes {
    let title_l = notes_lower(title)
    let body_l = notes_lower(body)
    let tags = extract_tags(body)
    let mut score = 0
    let mut all = true
    for term in terms {
      let in_title = notes_count_occurrences(title_l, term)
      let in_body = notes_count_occurrences(body_l, term)
      let mut in_tags = 0
      for tag in tags {
        if tag.contains(term) {
          in_tags += 1
        }
      }
      if in_title + in_body + in_tags == 0 {
        all = false
        break
      }
      score += in_title * 10 + in_tags * 5 + in_body
    }
    if all {
      // Snippet: first body line containing a term.
      let mut snippet = ""
      for line in notes_split_lines(body) {
        if notes_lower(line).contains(terms[0]) {
          snippet = notes_trim(line)
          break
        }
      }
      hits.push(NoteHit::{ title, score, snippet, })
    }
  }
  for i in 1..<hits.length() {
    let mut j = i
    while j > 0 && hits[j].score > hits[j - 1].score {
      let tmp = hits[j]
      hits[j] = hits[j - 1]
      hits[j - 1] = tmp
      j -= 1
    }
  }
  hits
}
