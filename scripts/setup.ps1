# One-command demo setup for Windows / PowerShell.
# Prereq: Salesforce CLI installed and a Dev Hub authorized
#         (sf org login web --set-default-dev-hub).
#
# Usage:  ./scripts/setup.ps1            (alias defaults to "bru-demo")
#         ./scripts/setup.ps1 my-alias
param([string]$Alias = "bru-demo")

$ErrorActionPreference = "Stop"

Write-Host "==> Creating scratch org '$Alias' (7-day)..." -ForegroundColor Cyan
sf org create scratch --definition-file config/project-scratch-def.json --alias $Alias --set-default --duration-days 7

Write-Host "==> Deploying metadata..." -ForegroundColor Cyan
sf project deploy start --target-org $Alias

Write-Host "==> Assigning permission set..." -ForegroundColor Cyan
sf org assign permset --name Bulk_Record_Updater_Demo --target-org $Alias

Write-Host "==> Seeding sample data..." -ForegroundColor Cyan
sf apex run --file scripts/apex/seed.apex --target-org $Alias

Write-Host "==> Opening the demo..." -ForegroundColor Green
sf org open --target-org $Alias --path "/lightning/n/Bulk_Record_Updater_Demo"
