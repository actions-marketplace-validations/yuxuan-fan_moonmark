///|
/// Wiki rendering: heading ids and wikilinks (opt-in only;
/// the CommonMark/GFM paths must stay byte-identical).

///|
test "wiki: heading ids use GitHub slugs, duplicates suffixed" {
  assert_eq(
    @moonmark.render_wiki("# Hello World\n\n## Hello World\n"),
    "<h1 id=\"hello-world\">Hello World</h1>\n" +
    "<h2 id=\"hello-world-1\">Hello World</h2>\n",
  )
}

///|
test "wiki: heading id matches table_of_contents anchor" {
  let md = "# Café au lait!\n\ntext\n"
  let toc = @moonmark.table_of_contents(md)
  assert_true(
    @moonmark.render_wiki(md).contains("id=\"" + toc[0].anchor + "\""),
  )
}

///|
test "wiki: wikilink forms" {
  assert_eq(
    @moonmark.render_wiki(
      "See [[Page Name]], [[Page Name|the label]], " +
      "[[Page Name#Section One]] and [[#Local]].\n",
    ),
    "<p>See <a href=\"page-name.html\">Page Name</a>, " +
    "<a href=\"page-name.html\">the label</a>, " +
    "<a href=\"page-name.html#section-one\">Page Name</a> and " +
    "<a href=\"#local\">Local</a>.</p>\n",
  )
}

///|
test "wiki: wikilink in heading and list, not in code" {
  let html = @moonmark.render_wiki(
    "# About [[MoonBit]]\n\n- [[A]]\n\n`[[Not A Link]]`\n",
  )
  assert_true(html.contains("<a href=\"moonbit.html\">MoonBit</a>"))
  assert_true(html.contains("<a href=\"a.html\">A</a>"))
  assert_true(html.contains("<code>[[Not A Link]]</code>"))
}

///|
test "wiki: empty wikilink falls back to literal text" {
  assert_eq(@moonmark.render_wiki("a [[]] b\n"), "<p>a [[]] b</p>\n")
}

///|
test "wiki: default renderers unchanged" {
  assert_eq(
    @moonmark.render("# Hi\n\n[[Page]]\n"),
    "<h1>Hi</h1>\n<p>[[Page]]</p>\n",
  )
  assert_eq(@moonmark.render_gfm("# Hi\n"), "<h1>Hi</h1>\n")
}

///|
test "wiki: heading ids without wikilinks" {
  assert_eq(
    @moonmark.render_with_heading_ids(
      "# Hi There\n\n[[Page]]\n",
      @moonmark.commonmark_options(),
    ),
    "<h1 id=\"hi-there\">Hi There</h1>\n<p>[[Page]]</p>\n",
  )
}
