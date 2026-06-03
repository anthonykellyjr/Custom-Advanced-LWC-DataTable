#!/usr/bin/env bash
# One-command demo setup for macOS / Linux.
# Prereq: Salesforce CLI installed and a Dev Hub authorized
#         (sf org login web --set-default-dev-hub).
#
# Usage:  ./scripts/setup.sh            (alias defaults to "bru-demo")
#         ./scripts/setup.sh my-alias
set -euo pipefail

ALIAS="${1:-bru-demo}"

echo "==> Creating scratch org '$ALIAS' (7-day)..."
sf org create scratch --definition-file config/project-scratch-def.json --alias "$ALIAS" --set-default --duration-days 7

echo "==> Deploying metadata..."
sf project deploy start --target-org "$ALIAS"

echo "==> Assigning permission set..."
sf org assign permset --name Bulk_Record_Updater_Demo --target-org "$ALIAS"

echo "==> Seeding sample data..."
sf apex run --file scripts/apex/seed.apex --target-org "$ALIAS"

echo "==> Opening the demo..."
sf org open --target-org "$ALIAS" --path "/lightning/n/Bulk_Record_Updater_Demo"
