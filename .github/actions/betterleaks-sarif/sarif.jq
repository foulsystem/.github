# Converts a betterleaks 2 JSON report (`--output report.json`, see
# docs/schemas/finding.schema.json in betterleaks) to SARIF 2.1.0 for GitHub
# code scanning.
#
# The location: the finding's path, else its URL (an issue or a pull request
# from `betterleaks github`). Code scanning needs one, and a start line.
# betterleaks' end column is inclusive, SARIF's exclusive.
#
# The partial fingerprint keeps an alert across runs: the secret's SHA-256
# (betterleaks' fingerprint), its location and commit. The message gives the
# SHA-256 too: it is the line to add to `.betterleaksignore`.
#
# `$tool` (`--arg tool`) is the driver's name: the tool code scanning reports.

def location_uri: (.location.path // .attributes.url // "unknown") | ltrimstr("./");

def region:
  .location
  | {
      startLine: (.start_line // 1),
      startColumn: .start_column,
      endLine: .end_line,
      endColumn: (if .end_column then .end_column + 1 else null end)
    }
  | with_entries(select(.value != null));

def message:
  [
    .description,
    (.attributes["git.sha"] // empty | "Commit \(.)."),
    (.attributes.url // empty | "At \(.)."),
    (.match.fingerprint // empty | "To ignore it, add `\(.)` to `.betterleaksignore`.")
  ]
  | join(" ");

{
  "$schema": "https://json.schemastore.org/sarif-2.1.0.json",
  version: "2.1.0",
  runs: [
    {
      tool: {
        driver: {
          name: $tool,
          informationUri: "https://github.com/betterleaks/betterleaks",
          semanticVersion: .scan.betterleaks_version,
          rules: [
            .findings
            | unique_by(.rule_id)[]
            | {
                id: .rule_id,
                shortDescription: {text: .rule_id},
                fullDescription: {text: .description},
                properties: {tags: ["security", "secret"]}
              }
          ]
        }
      },
      results: [
        .findings[]
        | {
            ruleId: .rule_id,
            level: "error",
            message: {text: message},
            locations: [
              {
                physicalLocation: {
                  artifactLocation: {uri: location_uri},
                  region: region
                }
              }
            ],
            partialFingerprints: {
              "betterleaks/v1": ([.match.fingerprint, location_uri, .attributes["git.sha"]] | map(. // "") | join(":"))
            },
            properties: {confidence: .confidence}
          }
      ]
    }
  ]
}
