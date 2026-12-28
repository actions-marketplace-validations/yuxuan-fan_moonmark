///|
/// Wiki-style rendering: GitHub-style heading ids plus
/// wikilinks, layered on top of the normal renderer without
/// changing it. `render` / `render_gfm` output is untouched;
/// these entry points are opt-in, for note-taking / wiki
/// corpora (the shape brickfrog's lattice trial asked for:
/// wikilinks rendered as links, headings carrying ids).
///
/// Wikilink syntax:
/// - `[[Page Name]]` links to `page-name.html`, label
///   "Page Name";
/// - `[[Page Name|label]]` uses `label` as the link text;
/// - `[[Page Name#Section]]` links to
///   `page-name.html#section`;
/// - `[[#Section]]` links to `#section` on the same page.
///
/// Targets are slugified with the same GitHub rules as
/// heading anchors (`slugify`), so a wikilink to a heading
/// and the heading's own id agree. Embeds (`![[...]]`) are
/// not supported and render as ordinary Markdown.

///|
/// Render Markdown with heading ids (`<h2 id="...">`, GitHub
/// slug rules, duplicates suffixed `-1`, `-2`, … — the same
/// anchors `table_of_contents` reports) and wikilinks.
/// GFM extensions are on, as in `render_gfm`.
pub fn render_wiki(input : String) -> String {
  render_wiki_with_options(input, gfm_options())
}

///|
/// `render_wiki` with explicit options.
pub fn render_wiki_with_options(input : String, opts : Options) -> String {
  if opts.footnotes {
    let (cleaned, defs) = extract_footnotes(input)
    let (blocks, refs) = parse_document_with_options(cleaned, opts)
    let (html, _) = render_document_flags(blocks, refs, opts, defs, true, true)
    return html
  }
  let (blocks, refs) = parse_document_with_options(input, opts)
  let (html, _) = render_document_flags(blocks, refs, opts, Map([]), true, true)
  html
}

///|
/// Render Markdown with heading ids only (no wikilinks):
/// `render_with_options` plus `<hN id="slug">` anchors that
/// match `table_of_contents`.
pub fn render_with_heading_ids(input : String, opts : Options) -> String {
  if opts.footnotes {
    let (cleaned, defs) = extract_footnotes(input)
    let (blocks, refs) = parse_document_with_options(cleaned, opts)
    let (html, _) = render_document_flags(blocks, refs, opts, defs, true, false)
    return html
  }
  let (blocks, refs) = parse_document_with_options(input, opts)
  let (html, _) = render_document_flags(
    blocks,
    refs,
    opts,
    Map([]),
    true,
    false,
  )
  html
}

///|
/// Inline parse honouring the renderer's wikilink switch.
fn parse_inline_for(r : Renderer, text : Array[Char]) -> Array[Inline] {
  parse_inline_internal(text, r.refs, r.opts, r.footnote_labels, r.wikilinks)
}

///|
/// Trim ASCII spaces from both ends.
fn wiki_trim(s : String) -> String {
  let chars = s.to_array()
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi && chars[lo] == ' ' {
    lo += 1
  }
  while hi > lo && chars[hi - 1] == ' ' {
    hi -= 1
  }
  String::from_array(chars[lo:hi])
}

///|
/// Build the link node for wikilink inner text
/// (`Page`, `Page|label`, `Page#Section`, `#Section`), or
/// `None` when there is no target (empty page and section),
/// in which case the source renders as ordinary Markdown.
fn wikilink_node(inner : String) -> Inline? {
  let chars = inner.to_array()
  let mut pipe = -1
  for i, c in chars {
    if c == '|' && pipe < 0 {
      pipe = i
    }
  }
  let target_raw = if pipe < 0 {
    inner
  } else {
    String::from_array(chars[:pipe])
  }
  let label = if pipe < 0 { "" } else { String::from_array(chars[pipe + 1:]) }
  let target = wiki_trim(target_raw)
  let tchars = target.to_array()
  let mut hash = -1
  for i, c in tchars {
    if c == '#' && hash < 0 {
      hash = i
    }
  }
  let page = wiki_trim(
    if hash < 0 {
      target
    } else {
      String::from_array(tchars[:hash])
    },
  )
  let section = wiki_trim(
    if hash < 0 {
      ""
    } else {
      String::from_array(tchars[hash + 1:])
    },
  )
  if page == "" && section == "" {
    return None
  }
  let href = if page == "" {
    "#" + slugify(section)
  } else if section == "" {
    slugify(page) + ".html"
  } else {
    slugify(page) + ".html#" + slugify(section)
  }
  let text = if label != "" {
    label
  } else if page != "" {
    page
  } else {
    section
  }
  Some(Link([Text(text.to_array())], href, ""))
}
