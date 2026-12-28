///|
/// Kubernetes YAML audit example: parse a multi-document
/// manifest stream offline with `src/config` only (no Markdown
/// code is pulled in), then run a few deterministic checks a
/// reviewer would make by eye:
///
/// - every document has `apiVersion`, `kind` and
///   `metadata.name`;
/// - container images carry an explicit, non-`latest` tag;
/// - containers declare CPU/memory resource limits;
/// - a Service selector matches some workload's pod labels.
///
/// moonmark does the YAML parsing; the audit rules below are
/// this example's own logic. A real downstream user
/// (latticelog) builds its offline manifest audit the same
/// way — see the user story page linked from the README.
///
/// Run: `moon run examples/k8s-yaml-audit`

///|
/// Sample manifests: one Deployment (with two findings on
/// purpose) and one Service that selects it.
let manifests : String = "apiVersion: apps/v1\n" +
  "kind: Deployment\n" +
  "metadata:\n" +
  "  name: web\n" +
  "  labels:\n" +
  "    app: web\n" +
  "spec:\n" +
  "  replicas: 2\n" +
  "  selector:\n" +
  "    matchLabels:\n" +
  "      app: web\n" +
  "  template:\n" +
  "    metadata:\n" +
  "      labels:\n" +
  "        app: web\n" +
  "    spec:\n" +
  "      containers:\n" +
  "        - name: nginx\n" +
  "          image: nginx:latest\n" +
  "          ports:\n" +
  "            - containerPort: 80\n" +
  "        - name: sidecar\n" +
  "          image: example/sidecar:1.4.2\n" +
  "          resources:\n" +
  "            limits:\n" +
  "              cpu: \"500m\"\n" +
  "              memory: \"128Mi\"\n" +
  "---\n" +
  "apiVersion: v1\n" +
  "kind: Service\n" +
  "metadata:\n" +
  "  name: web\n" +
  "spec:\n" +
  "  selector:\n" +
  "    app: web\n" +
  "  ports:\n" +
  "    - port: 80\n" +
  "      targetPort: 80\n"

///|
/// Look up `key` in a JSON/YAML object value.
fn field(value : @config.JsonValue, key : String) -> @config.JsonValue? {
  match value {
    @config.JsonValue::Object(map) => map.get(key)
    _ => None
  }
}

///|
/// The string at `key`, or "" when absent / not a string.
fn field_string(value : @config.JsonValue, key : String) -> String {
  match field(value, key) {
    Some(@config.JsonValue::String(s)) => s
    _ => ""
  }
}

///|
/// Walk a dotted path such as "spec.template.spec".
fn at_path(
  value : @config.JsonValue,
  path : Array[String],
) -> @config.JsonValue? {
  let mut current = value
  for key in path {
    match field(current, key) {
      Some(next) => current = next
      None => return None
    }
  }
  Some(current)
}

///|
/// True when `image` has an explicit tag other than `latest`.
/// A digest pin (`name@sha256:...`) also counts as pinned.
fn image_pinned(image : String) -> Bool {
  if image.contains("@") {
    return true
  }
  // The tag is after the last ':' that follows the last '/'
  // (a ':' before that is a registry port).
  let chars = image.to_array()
  let mut last_slash = -1
  let mut last_colon = -1
  for i, c in chars {
    if c == '/' {
      last_slash = i
    }
    if c == ':' {
      last_colon = i
    }
  }
  if last_colon <= last_slash || last_colon == chars.length() - 1 {
    return false
  }
  let tag = String::from_array(chars[last_colon + 1:])
  tag != "latest"
}

///|
/// Audit one parsed document, appending findings.
fn audit_document(
  doc : @config.JsonValue,
  findings : Array[String],
  pod_labels : Array[Map[String, String]],
) -> Unit {
  let kind = field_string(doc, "kind")
  let name = match at_path(doc, ["metadata", "name"]) {
    Some(@config.JsonValue::String(s)) => s
    _ => ""
  }
  let kind_label = if kind == "" { "<unknown kind>" } else { kind }
  let name_label = if name == "" { "<unnamed>" } else { name }
  let where_ = kind_label + "/" + name_label
  if field_string(doc, "apiVersion") == "" {
    findings.push("\{where_}: missing apiVersion")
  }
  if kind == "" {
    findings.push("\{where_}: missing kind")
  }
  if name == "" {
    findings.push("\{where_}: missing metadata.name")
  }
  // Pod template labels, for the Service selector check.
  match at_path(doc, ["spec", "template", "metadata", "labels"]) {
    Some(@config.JsonValue::Object(labels)) => {
      let collected : Map[String, String] = Map([])
      for k, v in labels {
        match v {
          @config.JsonValue::String(s) => collected[k] = s
          _ => ()
        }
      }
      pod_labels.push(collected)
    }
    _ => ()
  }
  // Containers: image pinning and resource limits.
  match at_path(doc, ["spec", "template", "spec", "containers"]) {
    Some(@config.JsonValue::Array(containers)) =>
      for container in containers {
        let cname = field_string(container, "name")
        let image = field_string(container, "image")
        if image == "" {
          findings.push("\{where_} container \{cname}: missing image")
        } else if !image_pinned(image) {
          findings.push(
            "\{where_} container \{cname}: image '\{image}' is not pinned to a specific tag",
          )
        }
        match at_path(container, ["resources", "limits"]) {
          Some(@config.JsonValue::Object(_)) => ()
          _ =>
            findings.push(
              "\{where_} container \{cname}: no resources.limits declared",
            )
        }
      }
    _ => ()
  }
}

///|
fn main {
  match @config.yaml_parse_all(manifests) {
    Err(e) => println("YAML parse error: \{e}")
    Ok(docs) => {
      println("parsed \{docs.length()} documents")
      let findings : Array[String] = []
      let pod_labels : Array[Map[String, String]] = []
      for doc in docs {
        audit_document(doc, findings, pod_labels)
      }
      // Service selectors must match a workload's pod labels.
      for doc in docs {
        if field_string(doc, "kind") == "Service" {
          match at_path(doc, ["spec", "selector"]) {
            Some(@config.JsonValue::Object(selector)) => {
              let mut matched = false
              for labels in pod_labels {
                let mut all = true
                for k, v in selector {
                  match v {
                    @config.JsonValue::String(s) =>
                      if labels.get(k) != Some(s) {
                        all = false
                      }
                    _ => all = false
                  }
                }
                if all {
                  matched = true
                }
              }
              if !matched {
                let name = match at_path(doc, ["metadata", "name"]) {
                  Some(@config.JsonValue::String(s)) => s
                  _ => "<unnamed>"
                }
                findings.push(
                  "Service/\{name}: selector matches no workload pod labels",
                )
              }
            }
            _ => ()
          }
        }
      }
      if findings.length() == 0 {
        println("audit clean: no findings")
      } else {
        println("audit findings (\{findings.length()}):")
        for finding in findings {
          println("- \{finding}")
        }
      }
    }
  }
}
