# Bulk Record Updater (Salesforce LWC)

A Lightning Web Component for searching, filtering, and bulk-updating the status
of records in Salesforce. Users run a multi-parameter search, select any subset
of the results, and apply a new status value to the whole selection in one
action.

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

When you're done, tear the scratch org down with `npm run clean`.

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
- **Server-side validation** — the target status is validated against the
field's live picklist before any write, so an invalid value can't be persisted
even if the client is bypassed.
- **Test coverage** — filter permutations, bulk volume, and each validation
guard (empty selection, blank status, invalid value).

## Architecture

```
bulkRecordUpdater (LWC)
   │  imperative Apex calls
   ▼
BulkRecordUpdaterController (Apex, with sharing)
   ├── searchTickets(filters)   → parameterized SOQL, bind vars, MAX_ROWS cap
   ├── applyStatus(ids, status) → validate → bulk Database.update(partial)
   ├── getStatusValues()        → picklist for the bulk-action dropdown
   └── getPriorityValues()      → picklist for the priority filter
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
- **Validate against the picklist server-side.** Client dropdowns can be
bypassed, so the allowed values are re-checked in Apex before the write.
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

## Notes

This is a clean-room demonstration project written from scratch for portfolio
use. The `Ticket__c` object and all field/picklist values are generic samples,
not derived from any production org.

## License

MIT