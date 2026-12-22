# artifact-ops

A standalone Codex skill for publishing and operating static HTML artifacts on
[artifact.cafe](https://artifact.cafe) without putting API keys in projects,
prompts, command arguments, logs, or published files.

The bundled helper provides:

- isolated personal and FRAI credential profiles;
- site-based credential selection with conflict checks;
- secret and local-path preflight scans;
- immutable artifact version updates through local, non-secret metadata;
- HTTP verification after publication; and
- read-only status, workspace, artifact, and review-comment operations.

## Install

Codex loads user-level skills from `$HOME/.agents/skills`. Clone this repository
into that directory:

```bash
mkdir -p "$HOME/.agents/skills"
git clone https://github.com/joeeeeey/artifact-ops.git \
  "$HOME/.agents/skills/artifact-ops"
```

Codex normally detects the skill automatically. Restart Codex if it does not
appear. See the official OpenAI documentation for
[building and loading skills](https://learn.chatgpt.com/docs/build-skills).

Runtime requirements are Bash, curl, jq, ripgrep, rsync, Node.js/npx, and
network access. The `open` command currently uses the macOS `open` utility.

## Configure

The helper expects credentials outside the repository:

```text
personal: ~/.config/artifact/token
frai:     ~/.config/frai-artifact/token
```

Create only the profile you need. Each containing directory must have mode
`700`, and each token file must have mode `600`. Enter tokens through a private
editor or approved secret-management workflow; do not place them in shell
history or repository files.

The personal profile handles `artifact.cafe` and `www.artifact.cafe`. Other
`*.artifact.cafe` hostnames select the isolated FRAI profile. Environment
overrides and the complete credential rules are documented in
[`SKILL.md`](SKILL.md).

## Use

Invoke the skill in Codex with `$artifact-ops`, or run the helper directly:

```bash
scripts/artifact_ops.sh whoami
scripts/artifact_ops.sh list
scripts/artifact_ops.sh workspaces
scripts/artifact_ops.sh status <local-artifact-name>
```

Publishing is an external write and requires an explicit source, stable name,
title, and version notes:

```bash
scripts/artifact_ops.sh publish /absolute/path/to/page.html \
  --name example-guide \
  --title "Example Guide" \
  --notes "- Initial version"
```

Read [`SKILL.md`](SKILL.md) before publishing. It defines the authorization,
content review, destination, credential, verification, and comment-mutation
boundaries that callers must follow.

## Validate

The repository includes prompt eval cases in [`evals/evals.json`](evals/evals.json).
Run the local static checks with:

```bash
bash -n scripts/artifact_ops.sh
shellcheck -x scripts/artifact_ops.sh
jq empty evals/evals.json
```

## License

MITNC-1.0 (MIT + NO CLAUDE). See [`LICENSE`](LICENSE).
