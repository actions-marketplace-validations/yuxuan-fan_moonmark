///|
/// Note-graph, incremental rendering, and flow YAML key
/// locations: the code-level differentiation layer.

///|
test "notes: wikilink and tag extraction skips code" {
  let md = "# Title\n\nSee [[My Note|label]] and [[Other#Sec]] #moonbit #dev/log\n\n" +
    "`[[Not A Link]] #notatag`\n\n```\n[[Fenced]] #fenced\n```\n"
  let links = @moonmark.extract_wikilinks(md)
  assert_eq(links.length(), 2)
  assert_eq(links[0].page, "My Note")
  assert_eq(links[0].label, "label")
  assert_eq(links[1].section, "Sec")
  assert_eq(@moonmark.extract_tags(md), ["moonbit", "dev/log"])
}

///|
test "notes: backlinks, broken links, orphans, tag index" {
  let notes = [
    ("Alpha", "Links [[Beta]] and [[Missing]] #x\n"),
    ("Beta", "Back to [[alpha]] #x #y\n"),
    ("Lonely", "No links here.\n"),
  ]
  assert_eq(@moonmark.note_backlinks(notes, "Beta"), ["Alpha"])
  let broken = @moonmark.note_broken_links(notes)
  assert_eq(broken.length(), 1)
  assert_eq(broken[0].to_title, "Missing")
  assert_eq(@moonmark.note_orphans(notes), ["Lonely"])
  let index = @moonmark.note_tag_index(notes)
  assert_eq(index.length(), 2)
  assert_eq(index[0].0, "x")
  assert_eq(index[0].1, ["Alpha", "Beta"])
}

///|
test "notes: ranked search, title beats body" {
  let notes = [
    ("MoonBit Guide", "intro\n"),
    ("Other", "moonbit moonbit moonbit\n"),
    ("Nope", "nothing\n"),
  ]
  let hits = @moonmark.search_notes(notes, "moonbit")
  assert_eq(hits.length(), 2)
  assert_eq(hits[0].title, "MoonBit Guide")
  assert_true(hits[0].score > hits[1].score)
}

///|
test "incremental: unchanged blocks reused, output matches" {
  let doc = @moonmark.incremental_new()
  let v1 = "# Title\n\nFirst para.\n\nSecond para.\n"
  let html1 = @moonmark.incremental_render(doc, v1)
  assert_eq(html1, @moonmark.render_gfm(v1))
  let (_, misses1, fell1) = @moonmark.incremental_stats(doc)
  assert_eq(misses1, 3)
  assert_eq(fell1, false)
  let v2 = "# Title\n\nFirst para, edited.\n\nSecond para.\n"
  let html2 = @moonmark.incremental_render(doc, v2)
  assert_eq(html2, @moonmark.render_gfm(v2))
  let (hits2, misses2, _) = @moonmark.incremental_stats(doc)
  assert_eq(hits2, 2)
  assert_eq(misses2, 1)
}

///|
test "incremental: interacting blocks fall back to full render" {
  let doc = @moonmark.incremental_new()
  let md = "Text[^a].\n\n[^a]: note\n"
  let html = @moonmark.incremental_render(doc, md)
  assert_eq(html, @moonmark.render_gfm(md))
  let (_, _, fell) = @moonmark.incremental_stats(doc)
  assert_eq(fell, true)
}

///|
test "yaml locations: flow collection keys located" {
  let yaml = "spec: {replicas: 2, template: {labels: {app: web}}}\n" +
    "ports: [{port: 80}, {port: 443}]\n" +
    "name: \"{not: a key}\"\n"
  match @moonmark.yaml_key_locations(yaml) {
    Ok(locs) => {
      let paths : Array[String] = []
      for loc in locs {
        paths.push(loc.path)
      }
      assert_true(paths.contains("spec.replicas"))
      assert_true(paths.contains("spec.template.labels.app"))
      assert_true(paths.contains("ports[0].port"))
      assert_true(paths.contains("ports[1].port"))
      assert_eq(paths.contains("name.not"), false)
    }
    Err(e) => fail("unexpected error: " + e)
  }
}
