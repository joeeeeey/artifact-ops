---
name: artifact-ops
description: >-
  Publish and operate static HTML artifacts on artifact.cafe with isolated
  personal and FRAI company credentials, safe preflight scans, immutable
  versioning, public URL verification, and review-comment workflows. Use this
  skill whenever the user mentions artifact.cafe or an *.artifact.cafe company
  subdomain, asks to publish/share an HTML artifact or review link, wants to
  update an existing artifact version, or needs artifact comments, status,
  workspace, or folder operations from any directory.
---

# Artifact Ops

Operate artifact.cafe from any working directory without copying account keys
into projects, prompts, command arguments, logs, or published files.

Runtime dependencies are bash, curl, jq, rg, Node.js/npx, and network access.

## Credential profiles

Keep personal and company account keys isolated:

```text
personal: ~/.config/artifact/token
frai:     ~/.config/frai-artifact/token
```

Each containing directory must be mode `700` and each token file mode `600`.
The bundled script reads the selected token into `ARTIFACT_CAFE_API_KEY` only
for the child CLI process. Never print either file, pass a key with `--api-key`,
store it in a task workspace, or include it in an artifact.

Select the credential from the site the user provides:

- `artifact.cafe` and `www.artifact.cafe` use the `personal` profile.
- Any other `*.artifact.cafe` hostname, including
  `hellyeah.artifact.cafe`, uses the `frai` profile.
- Pass the hostname or full URL through `--site`; the helper rejects external
  hosts and rejects a conflicting explicit profile.
- When no site is available, default to `personal`. Use `--profile frai` only
  when the user clearly asks for the company account without providing a URL.

Profile selection changes credentials and local metadata only. It does not
infer a publish destination. Continue to require an explicit `--workspace` for
team publication.

`ARTIFACT_CAFE_TOKEN_FILE` may point to another approved credential file. Use
that override only when the user explicitly selects a different account.

## Safety boundary

Publishing changes external state. Before a new publish or version update:

1. Confirm the user asked to publish or update the artifact in this session.
2. Confirm the content is static and has an `index.html` entry, or provide one
   HTML file for the helper to stage as `index.html`.
3. Inspect the artifact for credentials, private keys, tokens, local paths,
   customer-only data, and prohibited content.
4. Refuse phishing, credential harvesting, malware, hate/harassment, sexualized
   minor content, graphic threats/incitement, scams, spam, or illegal content.
5. Do not publish an entire repo or task workspace when only one prepared HTML
   file is intended.

The helper performs a high-confidence secret/local-path scan without printing
matching lines. This supplements human/source review; it is not proof that all
sensitive content is absent.

Deletion, visibility changes, password changes, and comment mutations require
the user's explicit authorization for that action. Reading metadata and open
comments is non-mutating.

## Preferred helper

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh <command> ...
```

### Check account authentication

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh whoami
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh whoami \
  --site https://hellyeah.artifact.cafe
```

The first command checks the personal account. The second automatically checks
the FRAI company account. Both print only safe account metadata and the selected
credential profile.

### Publish one HTML file

Use a stable lowercase `--name`; it identifies local publish metadata under the
selected profile's `artifacts/` directory. Reusing the same name with the same
profile publishes a new immutable version of that artifact.

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh publish \
  /absolute/path/to/guide.html \
  --name interviewcoder-openai-api \
  --title "InterviewCoder OpenAI API Guide" \
  --notes $'- Initial customer guide\n- Added API and billing examples'
```

The helper stages only that file as `index.html`, publishes with `--json` and
`--no-open`, stores non-secret artifact metadata, and verifies the returned URL
with HTTP. Report `url`, `artifactId`, `versionNumber`, `destination`, and
`destinationSource` to the user.

### Publish a prepared static folder

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh publish \
  /absolute/path/to/prepared-folder \
  --name design-review \
  --title "Design Review" \
  --notes "- Initial review build"
```

The folder must contain root `index.html`. The helper excludes Git metadata,
dependencies, environment files, private-key file types, and existing
artifact.cafe state before staging.

For a new artifact, omit destination flags to use the signed-in Personal
workspace. If the user explicitly names a team destination, add:

```bash
--workspace <handle> [--folder <name-or-id>]
```

Never infer a team workspace or folder from the artifact content.

For a company publish, pass both the company site for credential selection and
the explicit team destination:

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh publish \
  /absolute/path/to/prepared-folder \
  --name design-review \
  --title "Design Review" \
  --notes "- Updated review build" \
  --site https://hellyeah.artifact.cafe \
  --workspace hellyeah
```

### Verify an existing artifact

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh status interviewcoder-openai-api
```

### Open it in the browser

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh open interviewcoder-openai-api
```

### List account artifacts and workspaces

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh list
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh workspaces
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh list \
  --site hellyeah.artifact.cafe --workspace hellyeah
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh workspaces \
  --site hellyeah.artifact.cafe
```

### Read review comments

```bash
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh comments \
  interviewcoder-openai-api --status open --version current
~/.agents/skills/artifact-ops/scripts/artifact_ops.sh comments \
  company-review --site hellyeah.artifact.cafe \
  --status open --version current
```

Pulling comments is read-only. Ask before acknowledging, replying, resolving,
reopening, editing, or deleting a comment.

## Publish workflow

1. Keep Markdown or another durable source of truth beside the derived HTML.
2. Validate the HTML and render it at desktop/mobile sizes when layout matters.
3. Run the helper's publish command with an explicit title, stable name, and
   meaningful version notes.
4. Inspect the returned destination fields. Signed-in unattended publishes
   normally land in Personal unless explicit workspace placement applies.
5. Verify the public review URL returns HTTP 200. For text accessibility, also
   check `https://artifact.cafe/a/{slug}.md` when appropriate.
6. Record only the public URL, artifact ID, version, destination, and checks in
   durable task memory. Never record account or publish tokens.
7. If this belongs to a tracked task, update its status/handoff files and post a
   professional English Linear update without local paths.

## Local state

The helper stores:

```text
~/.config/artifact/token
~/.config/artifact/artifacts/<name>.json
~/.config/frai-artifact/token
~/.config/frai-artifact/artifacts/<name>.json
```

The tokens are secret. Each profile has separate per-artifact metadata so a
name or artifact ID cannot accidentally cross account boundaries. Per-artifact
JSON contains only non-secret linkage such as artifact ID, public URL, version,
source path, destination, and credential profile. It lets later sessions
publish a new version with the same `--name` from any directory and account.

The official CLI may create `.artifactcafe/config.json` inside its temporary
staging directory. The helper discards that directory after reading only safe
JSON output, so publish tokens do not enter source repositories.

## Error handling

- `credential_missing` or `credential_permissions`: repair the approved config
  file; never fall back to a token pasted into a command.
- `credential profile ... conflicts with --site`: remove the incorrect
  `--profile`; let the artifact.cafe hostname select the account.
- `content_scan_failed`: inspect the source privately and remove or replace the
  sensitive content. Do not print the matching line.
- `401 unauthorized`: verify the account key with `whoami`; do not retry with
  guessed credentials.
- `429 rate_limited`: honor the returned `retryAfter`; do not loop rapidly.
- Missing `index.html`: publish a single HTML file or prepare a correct static
  folder.
- Updating a linked artifact fails: confirm the local `--name` metadata points
  to an artifact owned by the current account before considering a new publish.

## Quality bar

A completed publish reports a verified clickable URL, destination, artifact ID,
and immutable version number. It also states whether credentials and local-path
scans passed, and whether publication produced a new artifact or a new version.
