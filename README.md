# Bulk Record Updater (Salesforce LWC)

[![CI](https://github.com/anthonykellyjr/Custom-Advanced-LWC-DataTable/actions/workflows/ci.yml/badge.svg)](https://github.com/anthonykellyjr/Custom-Advanced-LWC-DataTable/actions/workflows/ci.yml)

A Lightning Web Component for searching, filtering, and bulk-updating records in
Salesforce. Users run a multi-parameter search, select any subset of the results,
pick **which field** to change, and apply a new value to the whole selection in one
action. The update target is chosen at runtime, so the same component bulk-edits any
updateable picklist field (Status, Priority, …) — not just one hardcoded field.

Originally a project I built for a client with a large number of custom objects, MDT settings, and massive record numbers of each to be updated (hence serialized batchable Apex to track / persist progress in chunks, this is a self-contained sample built on a generic `Ticket__c` object. The
pattern applies to any object where agents or operators need to triage and
update records in bulk rather than one at a time.

## Try it in 60 seconds

**Have the Salesforce CLI + a Dev Hub?** One command spins up a scratch org, deploys
everything, seeds ~60 sample tickets, and opens the live component:

```bash
git clone https://github.com/anthonykellyjr/Custom-Advanced-LWC-DataTable.git
cd Custom-Advanced-LWC-DataTable
npm run demo          # or: ./scripts/setup.ps1   (Windows) / ./scripts/setup.sh (mac/Linux)
```
To spin up a demo and point it at a developer/scratch org:
* Download this repo and cd to its directory (in my case: `cd C:\Users\antho\code\Custom-Advanced-LWC-DataTable`)
* Deploy to desired org: `sf project deploy start --target-org mydev` (replace `mydev` with your org alias)
* Push permset: `sf org assign permset --name Bulk_Record_Updater_Demo --target-org mydev`
* Seed demo data: `sf apex run --file scripts/apex/seed.apex --target-org mydev`
* Open the app with the Bulk Updater: `sf org open --target-org mydev --path /lightning/n/Bulk_Record_Updater_Demo`
* When done, tear the scratch org down with `npm run clean`.

**No CLI?** Deploy straight to any Salesforce org (Developer Edition / sandbox), then
assign the **Bulk Record Updater Demo** permission set and open the **Bulk Record
Updater** app:

<a href="https://githubsfdeploy.herokuapp.com/?owner=anthonykellyjr&repo=Custom-Advanced-LWC-DataTable&ref=main">
  <img alt="Deploy to Salesforce" src="https://raw.githubusercontent.com/afawcett/githubsfdeploy/master/deploy.png">
</a>

> The button deploys metadata only — it does not run the seed script. After deploying,
> open the Developer Console and run the contents of `scripts/apex/seed.apex` (Debug →
> Open Execute Anonymous Window) to populate sample records.

## What it demonstrates

- **Custom LWC over `lightning-datatable`** — multi-parameter search panel
(free-text, two picklist filters, a created-date range), row selection, column
resizing, and a contextual bulk-action bar that only appears when rows are
selected.
- **Complex, injection-safe SOQL** — the controller builds a parameterized query
from a whitelisted set of filters, passing every dynamic value as a bind
variable instead of concatenating user input into the query string.
- **Governor-limit-safe bulk DML** — a single `Database.update` over the whole
selection with partial-success handling, plus a 200-record bulk test to prove
it holds up.
- **Generic, metadata-driven bulk update** — the controller discovers the
object's updateable picklist fields at runtime (`getEditableFields`) and applies
the change dynamically (`applyFieldUpdate`), so it isn't wired to any single
field. Add a picklist field to the object and it becomes bulk-editable with zero
Apex changes.
- **Server-side validation** — the target field is checked for updateability and
(for picklists) the value is validated against the field's live picklist before
any write, so a bad value can't be persisted even if the client is bypassed.
- **Test coverage** — filter permutations, bulk volume, generic updates across
*two different* fields, and each validation guard (empty selection, blank/unknown
field, blank/invalid value).

## Architecture

```
bulkRecordUpdater (LWC)
   │  imperative Apex calls
   ▼
BulkRecordUpdaterController (Apex, with sharing)
   ├── searchTickets(filters)                → parameterized SOQL, bind vars, MAX_ROWS cap
   ├── applyFieldUpdate(ids, field, value)   → validate field + value → bulk Database.update(partial)
   ├── getEditableFields()                   → updateable picklist fields for the bulk-action selector
   └── getFieldValues(fieldApiName)          → active picklist values for any field
   ▼
Ticket__c (custom object: Subject__c, Status__c, Priority__c, Assigned_To__c)
```

## Design decisions

- **Filters as a class, not many params.** `SearchFilters` keeps the imperative
Apex call on the client clean and makes adding a new filter a one-line change
on each side rather than a new method signature.
- **Whitelisted dynamic SOQL over raw query strings.** The UI needs a flexible
multi-field search, but accepting raw SOQL from the client is unsafe. Building
the `WHERE` clause from known fields with bind variables gives the flexibility
without the injection surface.
- **Partial-success bulk update.** `Database.update(records, false)` means one
bad row doesn't fail the whole batch; the method reports how many succeeded and
only throws if nothing did.
- **Runtime field target, not a hardcoded field.** The field to update is passed
in and applied with dynamic `SObject.put()`, so one method covers every field
instead of one method per field. The set of editable fields is discovered from
the schema rather than enumerated in code.
- **Validate the field and value server-side.** Client dropdowns can be bypassed,
so the field's updateability and (for picklists) the value are re-checked in Apex
before the write.
- **Row cap (`MAX_ROWS`).** Keeps the datatable responsive and the query well
clear of row/heap limits on large orgs; in a real deployment this would pair
with pagination or a "refine your search" prompt.

## What's in the demo setup

The repo ships everything needed to stand the demo up automatically:

| Path | Purpose |
|---|---|
| `config/project-scratch-def.json` | Scratch org definition (Developer edition) |
| `scripts/apex/seed.apex` | Inserts ~60 varied `Ticket__c` records (idempotent, re-runnable) |
| `scripts/setup.ps1` / `setup.sh` | One-command wrapper: create → deploy → permset → seed → open |
| `package.json` | `npm run demo` (full flow) and `npm run clean` (delete scratch org) |
| `flexipages/Bulk_Record_Updater_Demo` | App page that hosts the component |
| `tabs` + `applications/Bulk_Record_Updater_Demo` | Tab + Lightning app so the org opens straight to it |
| `permissionsets/Bulk_Record_Updater_Demo` | Object / field / Apex / tab access |

## Manual deploy (existing org, no scratch)

```bash
sf org login web --alias devorg
sf project deploy start --source-dir force-app --target-org devorg
sf org assign permset --name Bulk_Record_Updater_Demo --target-org devorg
sf apex run --file scripts/apex/seed.apex --target-org devorg

# run the tests
sf apex run test --class-names BulkRecordUpdaterControllerTest \
  --result-format human --target-org devorg
```

Then open the **Bulk Record Updater** app from the App Launcher, or drop the
component onto any App, Home, or Record page via the Lightning App Builder.

## Continuous integration

`.github/workflows/ci.yml` runs on every push / PR to `main`: it spins up a fresh
scratch org, deploys the source, assigns the permission set, and runs the Apex
tests (`RunLocalTests`, with code coverage), then deletes the scratch org.

It needs one repo secret so it can reach a Dev Hub:

```bash
# 1. Authorize your Dev Hub locally (once)
sf org login web --set-default-dev-hub --alias devhub

# 2. Print its reusable auth URL
sf org display --target-org devhub --verbose --json
#    → copy the value of "sfdxAuthUrl" (starts with force://...)

# 3. In GitHub: Settings → Secrets and variables → Actions → New repository secret
#    Name:  DEVHUB_SFDX_URL
#    Value: <the force://... URL>
```

If the secret is absent (e.g. on a fork), the org steps are skipped so the build
still passes. Treat that auth URL like a password — it grants access to your Dev Hub.

## Notes

This is a clean-room demonstration project written from scratch for portfolio
use. The `Ticket__c` object and all field/picklist values are generic samples,
not derived from any production org.

## License

MIT
