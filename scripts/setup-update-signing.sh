#!/bin/bash
# Creates the key that signs PortWatch updates. Repository owner only, run once.
#
#   1. GitHub environment "release", usable by workflows running on main only
#   2. a new Ed25519 key: private half in that environment's UPDATE_SIGNING_KEY secret, with a
#      backup in the login Keychain (GitHub secrets can't be read back, and losing the key would
#      leave installed apps unable to accept any further update)
#   3. the public half written into UpdateVerifier.swift
#
# The private key is never printed, written to disk, or passed on a command line.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="Alex375/port-watch"
SERVICE="PortWatch update signing key"
SOURCE="PortWatch/Sources/UpdateVerifier.swift"
EMPTY_KEYS='static let trustedPublicKeys: [String] = []'

if security find-generic-password -s "$SERVICE" > /dev/null 2>&1; then
    echo "A signing key already exists in the Keychain (\"$SERVICE\"). Nothing changed." >&2
    exit 1
fi
if ! grep -qF "$EMPTY_KEYS" "$SOURCE"; then
    echo "$SOURCE already trusts a key. Nothing changed." >&2
    exit 1
fi

TOOL_DIR=$(mktemp -d)
trap 'rm -rf "$TOOL_DIR"' EXIT
swiftc "$SOURCE" scripts/sign-update/main.swift -o "$TOOL_DIR/sign-update"

echo "Restricting the \"release\" environment to main..."
gh api -X PUT "repos/$REPO/environments/release" --silent --input - <<'JSON'
{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
POLICIES="repos/$REPO/environments/release/deployment-branch-policies"
if [ -z "$(gh api "$POLICIES" --jq '.branch_policies[].name')" ]; then
    gh api -X POST "$POLICIES" -f name=main -f type=branch --silent
fi
FOUND=$(gh api "$POLICIES" --jq '[.branch_policies[] | "\(.type):\(.name)"] | join(",")')
if [ "$FOUND" != "branch:main" ]; then
    echo "The release environment must allow only the main branch, but allows: $FOUND" >&2
    exit 1
fi

PRIVATE_KEY=$("$TOOL_DIR/sign-update" keygen)
PUBLIC_KEY=$(UPDATE_SIGNING_KEY="$PRIVATE_KEY" "$TOOL_DIR/sign-update" public-key)

# Through stdin, so the key never shows up in a process list. -T "" makes every later read ask.
printf 'add-generic-password -a "%s" -s "%s" -T "" -w "%s"\n' "$REPO" "$SERVICE" "$PRIVATE_KEY" | security -i
security find-generic-password -s "$SERVICE" > /dev/null

if ! printf '%s' "$PRIVATE_KEY" | gh secret set UPDATE_SIGNING_KEY --env release --repo "$REPO"; then
    security delete-generic-password -s "$SERVICE" > /dev/null
    echo "Could not store the secret on GitHub. The Keychain copy was removed." >&2
    exit 1
fi
unset PRIVATE_KEY

# Base64 has no "|" or "&", so it is safe in a sed replacement.
sed -i '' "s|static let trustedPublicKeys: \[String\] = \[\]|static let trustedPublicKeys: [String] = [\"$PUBLIC_KEY\"]|" "$SOURCE"
grep -qF "$PUBLIC_KEY" "$SOURCE"
echo "Done. Public key $PUBLIC_KEY added to $SOURCE — commit it."
