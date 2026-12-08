#!/usr/bin/env bash
# Runs at vessel boot in lexical order before the agent starts; never bake static secrets into the image.
# Append `export KEY=VALUE` or `unset KEY` lines to "$POSEIDON_ORG_ENV" to pass variables to the session.
set -euo pipefail

: "${POSEIDON_ORG_ENV:?}"
