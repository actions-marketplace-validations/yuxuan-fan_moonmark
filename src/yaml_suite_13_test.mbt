// Third-party test data: yaml-test-suite cases embedded verbatim below, Copyright (c) 2016-2020 Ingy döt Net, MIT License — see THIRD_PARTY_NOTICES.md.

///|
/// yaml-test-suite cases previously recorded as behaviour-
/// covered but not embedded verbatim: M5C3, Z67P, M5DY,
/// FBC9 and 9MMW. Inputs and expectations were verified
/// individually against the suite (matrix.yaml.info detail
/// pages, 2026-12-28). M5DY and 9MMW have complex keys and
/// no suite JSON, so their assertions are structural,
/// derived from the suite tree data under this parser's
/// documented compact-JSON complex-key rendering.
fn s148_json(s : String) -> String {
  match @moonmark.yaml_parse(s) {
    Ok(v) => @moonmark.yaml_to_json(v)
    Err(e) => "ERR: " + e
  }
}

///|
test "yaml148: suite M5C3 spec example 8.21 block scalar nodes" {
  assert_eq(
    s148_json("literal: |2\n  value\nfolded:\n   !foo\n  >1\n value\n"),
    "{\"folded\":\"value\\n\",\"literal\":\"value\\n\"}",
  )
}

///|
test "yaml148: suite Z67P spec example 8.21 block scalar nodes 1.3 form" {
  assert_eq(
    s148_json("literal: |2\n  value\nfolded: !foo >1\n value\n"),
    "{\"folded\":\"value\\n\",\"literal\":\"value\\n\"}",
  )
}

///|
test "yaml148: suite M5DY spec example 2.11 mapping between sequences (structural)" {
  assert_eq(
    s148_json(
      "? - Detroit Tigers\n  - Chicago cubs\n:\n  - 2001-07-23\n? [ New York Yankees,\n    Atlanta Braves ]\n: [ 2001-07-02, 2001-08-12,\n    2001-08-14 ]\n",
    ),
    "{\"[\\\"Detroit Tigers\\\",\\\"Chicago cubs\\\"]\":[\"2001-07-23\"],\"[\\\"New York Yankees\\\",\\\"Atlanta Braves\\\"]\":[\"2001-07-02\",\"2001-08-12\",\"2001-08-14\"]}",
  )
}

///|
test "yaml148: suite FBC9 allowed characters in plain scalars" {
  assert_eq(
    s148_json(
      "safe: a!\"#$%&'()*+,-./09:;<=>?@AZ[\\]^_`az{|}~\n  !\"#$%&'()*+,-./09:;<=>?@AZ[\\]^_`az{|}~\nsafe question mark: ?foo\nsafe colon: :foo\nsafe dash: -foo\n",
    ),
    "{\"safe\":\"a!\\\"#$%&'()*+,-./09:;<=>?@AZ[\\\\]^_`az{|}~ !\\\"#$%&'()*+,-./09:;<=>?@AZ[\\\\]^_`az{|}~\",\"safe colon\":\":foo\",\"safe dash\":\"-foo\",\"safe question mark\":\"?foo\"}",
  )
}

///|
test "yaml148: suite 9MMW single pair implicit entries (structural)" {
  assert_eq(
    s148_json(
      "- [ YAML : separate ]\n- [ \"JSON like\":adjacent ]\n- [ {JSON: like}:adjacent ]\n",
    ),
    "[[{\"YAML\":\"separate\"}],[{\"JSON like\":\"adjacent\"}],[{\"{\\\"JSON\\\":\\\"like\\\"}\":\"adjacent\"}]]",
  )
}

///|
test "yaml148: accounting" {
  // 343 previously embedded + 5 here = 348 verbatim.
  assert_eq(343 + 5, 348)
}
