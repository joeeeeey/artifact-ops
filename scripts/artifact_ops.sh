#!/usr/bin/env bash
set -euo pipefail

PERSONAL_CONFIG_ROOT="${ARTIFACT_OPS_CONFIG_ROOT:-$HOME/.config/artifact}"
FRAI_CONFIG_ROOT="${ARTIFACT_OPS_FRAI_CONFIG_ROOT:-$HOME/.config/frai-artifact}"
CLI_PACKAGE="${ARTIFACT_CAFE_CLI_PACKAGE:-artifact-cafe@latest}"
PROFILE="${ARTIFACT_OPS_PROFILE:-}"
SITE=''
SITE_HOST=''
CONFIG_ROOT=''
TOKEN_FILE=''
METADATA_DIR=''
STAGE=''

cleanup() {
  if [[ -n "$STAGE" && -d "$STAGE" ]]; then
    find "$STAGE" -depth -delete 2>/dev/null || true
  fi
  unset API_KEY 2>/dev/null || true
}
trap cleanup EXIT

die() {
  printf 'artifact-ops: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage:
  artifact_ops.sh whoami [--site <artifact.cafe-host-or-url>] [--profile personal|frai]
  artifact_ops.sh publish <html-file|static-folder> --name <name> --title <title> --notes <notes> [--workspace <handle>] [--folder <name-or-id>] [--site <host-or-url>] [--profile personal|frai]
  artifact_ops.sh status <name> [--site <host-or-url>] [--profile personal|frai]
  artifact_ops.sh open <name> [--site <host-or-url>] [--profile personal|frai]
  artifact_ops.sh list [--workspace <handle>] [--site <host-or-url>] [--profile personal|frai]
  artifact_ops.sh workspaces [--site <host-or-url>] [--profile personal|frai]
  artifact_ops.sh comments <name> [artifact-cafe comments options] [--site <host-or-url>] [--profile personal|frai]

Credential selection:
  artifact.cafe or www.artifact.cafe -> personal (~/.config/artifact)
  any other *.artifact.cafe host     -> frai (~/.config/frai-artifact)
EOF
}

site_host() {
  local value="$1"
  node - "$value" <<'NODE'
const value = process.argv[2];
try {
  const url = new URL(/^[a-z][a-z0-9+.-]*:\/\//i.test(value) ? value : `https://${value}`);
  const hostname = url.hostname.toLowerCase().replace(/\.$/, '');
  if (!hostname) process.exit(2);
  process.stdout.write(hostname);
} catch {
  process.exit(2);
}
NODE
}

configure_profile() {
  local derived_profile=''
  if [[ -n "$SITE" ]]; then
    if ! SITE_HOST="$(site_host "$SITE")"; then
      die "invalid --site value"
    fi
    case "$SITE_HOST" in
      artifact.cafe|www.artifact.cafe)
        derived_profile='personal'
        ;;
      *.artifact.cafe)
        derived_profile='frai'
        ;;
      *)
        die "unsupported --site host: $SITE_HOST"
        ;;
    esac
  fi

  if [[ -n "$PROFILE" && "$PROFILE" != 'personal' && "$PROFILE" != 'frai' ]]; then
    die "--profile must be personal or frai"
  fi
  if [[ -n "$PROFILE" && -n "$derived_profile" && "$PROFILE" != "$derived_profile" ]]; then
    die "credential profile $PROFILE conflicts with --site $SITE_HOST"
  fi
  PROFILE="${PROFILE:-${derived_profile:-personal}}"

  case "$PROFILE" in
    personal) CONFIG_ROOT="$PERSONAL_CONFIG_ROOT" ;;
    frai) CONFIG_ROOT="$FRAI_CONFIG_ROOT" ;;
  esac
  TOKEN_FILE="${ARTIFACT_CAFE_TOKEN_FILE:-$CONFIG_ROOT/token}"
  METADATA_DIR="$CONFIG_ROOT/artifacts"
}

parse_global_options() {
  local args=("$@")
  REMAINING_ARGS=()
  while [[ ${#args[@]} -gt 0 ]]; do
    case "${args[0]}" in
      --site)
        [[ ${#args[@]} -ge 2 ]] || die "--site needs a value"
        SITE="${args[1]}"
        args=("${args[@]:2}")
        ;;
      --site=*)
        SITE="${args[0]#--site=}"
        args=("${args[@]:1}")
        ;;
      --profile)
        [[ ${#args[@]} -ge 2 ]] || die "--profile needs a value"
        PROFILE="${args[1]}"
        args=("${args[@]:2}")
        ;;
      --profile=*)
        PROFILE="${args[0]#--profile=}"
        args=("${args[@]:1}")
        ;;
      *)
        REMAINING_ARGS+=("${args[0]}")
        args=("${args[@]:1}")
        ;;
    esac
  done
}

ensure_config() {
  mkdir -p "$CONFIG_ROOT" "$METADATA_DIR"
  chmod 700 "$CONFIG_ROOT" "$METADATA_DIR"
}

load_api_key() {
  [[ -f "$TOKEN_FILE" ]] || die "credential_missing: $TOKEN_FILE"
  local mode
  mode="$(stat -f '%Lp' "$TOKEN_FILE" 2>/dev/null || stat -c '%a' "$TOKEN_FILE" 2>/dev/null || true)"
  [[ "$mode" == "600" ]] || die "credential_permissions: expected mode 600 on $TOKEN_FILE"
  API_KEY="$(tr -d '\r\n' < "$TOKEN_FILE")"
  [[ -n "$API_KEY" ]] || die "credential_empty: $TOKEN_FILE"
}

run_cli() {
  load_api_key
  ARTIFACT_CAFE_API_KEY="$API_KEY" \
    ARTIFACT_CAFE_AGENT="Codex artifact-ops" \
    npx --yes "$CLI_PACKAGE" "$@"
  unset API_KEY
}

valid_name() {
  [[ "$1" =~ ^[a-z0-9][a-z0-9._-]{1,79}$ ]]
}

metadata_file() {
  printf '%s/%s.json\n' "$METADATA_DIR" "$1"
}

scan_content() {
  local root="$1"
  local secret_pattern='BEGIN (RSA |OPENSSH |EC |DSA )?PRIVATE KEY|AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|ack_[A-Za-z0-9_-]{16,}|sk-[A-Za-z0-9_-]{20,}|eyJ[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\.'
  local local_path_pattern='/Users/[^/[:space:]"'"'"'<>]+/|/tmp/'
  if rg -q -i --hidden --glob '!*.map' --glob '!node_modules/**' --glob '!.git/**' "$secret_pattern" "$root"; then
    die "content_scan_failed: possible credential or private key detected (matching content suppressed)"
  fi
  if rg -q --hidden --glob '!*.map' --glob '!node_modules/**' --glob '!.git/**' "$local_path_pattern" "$root"; then
    die "content_scan_failed: local-only filesystem path detected (matching content suppressed)"
  fi
}

stage_source() {
  local source="$1"
  local stage="$2"
  if [[ -f "$source" ]]; then
    [[ "$source" == *.html || "$source" == *.htm ]] || die "single-file publish requires HTML"
    cp "$source" "$stage/index.html"
    return
  fi
  [[ -d "$source" ]] || die "source not found: $source"
  [[ -f "$source/index.html" ]] || die "static folder must contain root index.html"
  rsync -a \
    --exclude '.git' \
    --exclude '.gitignore' \
    --exclude 'node_modules' \
    --exclude '.env*' \
    --exclude '*.pem' \
    --exclude '*.key' \
    --exclude '.artifactcafe' \
    "$source/" "$stage/"
}

publish_artifact() {
  [[ $# -ge 1 ]] || { usage; exit 2; }
  local source="$1"
  shift
  local name='' title='' notes='' workspace='' folder=''
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --name) [[ $# -ge 2 ]] || die "--name needs a value"; name="$2"; shift 2 ;;
      --title) [[ $# -ge 2 ]] || die "--title needs a value"; title="$2"; shift 2 ;;
      --notes) [[ $# -ge 2 ]] || die "--notes needs a value"; notes="$2"; shift 2 ;;
      --workspace) [[ $# -ge 2 ]] || die "--workspace needs a value"; workspace="$2"; shift 2 ;;
      --folder) [[ $# -ge 2 ]] || die "--folder needs a value"; folder="$2"; shift 2 ;;
      *) die "unknown publish option: $1" ;;
    esac
  done

  [[ -n "$name" && -n "$title" && -n "$notes" ]] || die "publish requires --name, --title, and --notes"
  valid_name "$name" || die "--name must be 2-80 lowercase letters, numbers, dot, underscore, or hyphen"
  [[ -z "$folder" || -n "$workspace" ]] || die "--folder requires explicit --workspace"

  ensure_config
  STAGE="$(mktemp -d "${TMPDIR:-/tmp}/artifact-ops.XXXXXX")"
  stage_source "$source" "$STAGE"
  scan_content "$STAGE"

  if command -v html-validate >/dev/null 2>&1; then
    html-validate "$STAGE/index.html" >/dev/null
  else
    npx --yes html-validate "$STAGE/index.html" >/dev/null
  fi

  local meta artifact_id
  meta="$(metadata_file "$name")"
  artifact_id=''
  if [[ -f "$meta" ]]; then
    artifact_id="$(jq -r '.artifactId // empty' "$meta")"
  fi

  local args=(publish "$STAGE" --title "$title" --notes "$notes" --json --no-open)
  [[ -z "$artifact_id" ]] || args+=(--artifact "$artifact_id")
  [[ -z "$workspace" ]] || args+=(--workspace "$workspace")
  [[ -z "$folder" ]] || args+=(--folder "$folder")

  local result
  result="$(run_cli "${args[@]}")"
  jq -e '.artifactId and .url and .versionNumber and .destination and .destinationSource' >/dev/null <<<"$result" \
    || die "publish returned an unexpected response"

  local url http_code source_abs
  url="$(jq -r '.url' <<<"$result")"
  http_code="$(curl -sS -L -o /dev/null -w '%{http_code}' --max-time 30 "$url")"
  [[ "$http_code" == "200" ]] || die "published URL verification failed with HTTP $http_code"
  source_abs="$(cd "$(dirname "$source")" && printf '%s/%s' "$PWD" "$(basename "$source")")"

  jq -n \
    --arg name "$name" \
    --arg source "$source_abs" \
    --arg credentialProfile "$PROFILE" \
    --arg siteHost "$SITE_HOST" \
    --arg artifactId "$(jq -r '.artifactId' <<<"$result")" \
    --arg url "$url" \
    --arg destination "$(jq -r '.destination' <<<"$result")" \
    --arg destinationSource "$(jq -r '.destinationSource' <<<"$result")" \
    --arg workspace "$(jq -r '.workspace // empty' <<<"$result")" \
    --argjson versionNumber "$(jq -r '.versionNumber' <<<"$result")" \
    '{name:$name,source:$source,credentialProfile:$credentialProfile,siteHost:(if $siteHost=="" then null else $siteHost end),artifactId:$artifactId,url:$url,versionNumber:$versionNumber,destination:$destination,destinationSource:$destinationSource,workspace:(if $workspace=="" then null else $workspace end)}' \
    > "$meta"
  chmod 600 "$meta"

  jq --arg credentialProfile "$PROFILE" --arg siteHost "$SITE_HOST" \
    '{artifactId,url,versionNumber,destination,destinationSource,workspace,folder,filesUploaded,ignored,skippedFiles} + {httpStatus:200,contentScan:"passed",credentialProfile:$credentialProfile,siteHost:(if $siteHost=="" then null else $siteHost end)}' \
    <<<"$result"
}

read_metadata() {
  ensure_config
  valid_name "$1" || die "invalid artifact name"
  local meta
  meta="$(metadata_file "$1")"
  [[ -f "$meta" ]] || die "artifact metadata not found for name: $1"
  printf '%s\n' "$meta"
}

parse_global_options "$@"
set -- "${REMAINING_ARGS[@]}"
configure_profile

case "${1:-}" in
  whoami)
    shift
    [[ $# -eq 0 ]] || { usage; exit 2; }
    run_cli whoami --json | jq --arg credentialProfile "$PROFILE" --arg siteHost "$SITE_HOST" \
      '{id,email,name,credentialProfile:$credentialProfile,siteHost:(if $siteHost=="" then null else $siteHost end)}'
    ;;
  publish)
    shift
    publish_artifact "$@"
    ;;
  status)
    shift
    [[ $# -eq 1 ]] || { usage; exit 2; }
    meta="$(read_metadata "$1")"
    url="$(jq -r '.url' "$meta")"
    code="$(curl -sS -L -o /dev/null -w '%{http_code}' --max-time 30 "$url")"
    jq --arg httpStatus "$code" --arg credentialProfile "$PROFILE" \
      '. + {httpStatus:($httpStatus|tonumber),credentialProfile:$credentialProfile}' "$meta"
    ;;
  open)
    shift
    [[ $# -eq 1 ]] || { usage; exit 2; }
    meta="$(read_metadata "$1")"
    open "$(jq -r '.url' "$meta")"
    ;;
  list)
    shift
    if [[ $# -eq 0 ]]; then
      run_cli list --json
    elif [[ $# -eq 2 && "$1" == '--workspace' ]]; then
      run_cli list --json --workspace "$2"
    else
      usage
      exit 2
    fi
    ;;
  workspaces)
    shift
    [[ $# -eq 0 ]] || { usage; exit 2; }
    run_cli workspaces --json
    ;;
  comments)
    shift
    [[ $# -ge 1 ]] || { usage; exit 2; }
    name="$1"
    shift
    meta="$(read_metadata "$name")"
    artifact_id="$(jq -r '.artifactId' "$meta")"
    run_cli comments --artifact "$artifact_id" --json "$@"
    ;;
  *)
    usage
    exit 2
    ;;
esac
