# moonmark GitHub Action

Lint Markdown, check relative links and heading jumps in CI.
Link checking covers inline links and images, reference-style
definitions and raw HTML `<a href>` / `<img src>`; a mistyped
`paths` entry or `fail-on` value fails the job instead of
checking nothing and passing. When problems are found, the log
ends with a link to report a false positive with a minimal
example.

```yaml
- uses: actions/checkout@v4
- uses: yuxuan-fan/moonmark@v0.37.0
  with:
    paths: docs README.md
    fail-on: any   # any | lint | links | headings | never
```
