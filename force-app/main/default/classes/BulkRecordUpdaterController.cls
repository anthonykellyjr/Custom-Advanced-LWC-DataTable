/**
 * @description Server-side controller for the bulkRecordUpdater LWC.
 *
 * Exposes a parameterized search over Ticket__c records and a bulk status
 * update operation. Both methods are written to be governor-limit safe so the
 * component behaves predictably on large result sets.
 *
 * The search method intentionally builds a parameterized SOQL string from a
 * small, whitelisted set of filter inputs rather than accepting raw SOQL from
 * the client — this keeps the query injection-safe while still supporting a
 * flexible multi-parameter search UI.
 */
public with sharing class BulkRecordUpdaterController {

    // Hard cap on rows returned to the UI. Keeps the datatable responsive and
    // keeps us well clear of heap/SOQL row limits even on large orgs.
    private static final Integer MAX_ROWS = 2000;

    /**
     * @description Lightweight wrapper for the filter criteria sent from the
     *              LWC. Using a class (rather than many @AuraEnabled params)
     *              keeps the imperative Apex call on the client tidy and makes
     *              the filter set easy to extend later.
     */
    public class SearchFilters {
        @AuraEnabled public String searchTerm { get; set; }      // matches Name / Subject__c
        @AuraEnabled public String status { get; set; }          // exact Status__c match
        @AuraEnabled public String priority { get; set; }        // exact Priority__c match
        @AuraEnabled public Date createdAfter { get; set; }      // CreatedDate >=
        @AuraEnabled public Date createdBefore { get; set; }     // CreatedDate <=
    }

    /**
     * @description Returns Ticket__c records matching the supplied filters.
     *              All dynamic values are passed as bind variables, never
     *              concatenated into the query string.
     * @param filters The filter criteria from the UI. May be null/blank fields.
     * @return List of matching Ticket__c records, capped at MAX_ROWS.
     */
    @AuraEnabled(cacheable=true)
    public static List<Ticket__c> searchTickets(SearchFilters filters) {
        if (filters == null) {
            filters = new SearchFilters();
        }

        // Collect WHERE clauses; each corresponds to a bind variable below.
        List<String> clauses = new List<String>();

        // Bind variables referenced by name in the query string.
        String searchTerm   = filters.searchTerm;
        String status       = filters.status;
        String priority     = filters.priority;
        Date   createdAfter  = filters.createdAfter;
        Date   createdBefore = filters.createdBefore;

        if (String.isNotBlank(searchTerm)) {
            // Wrap in wildcards for a contains-style match. Sanitize the user
            // input before using it in a LIKE bind.
            searchTerm = '%' + String.escapeSingleQuotes(searchTerm) + '%';
            clauses.add('(Name LIKE :searchTerm OR Subject__c LIKE :searchTerm)');
        }
        if (String.isNotBlank(status)) {
            clauses.add('Status__c = :status');
        }
        if (String.isNotBlank(priority)) {
            clauses.add('Priority__c = :priority');
        }
        if (createdAfter != null) {
            clauses.add('CreatedDate >= :createdAfter');
        }
        if (createdBefore != null) {
            clauses.add('CreatedDate <= :createdBefore');
        }

        String query =
            'SELECT Id, Name, Subject__c, Status__c, Priority__c, ' +
            'Assigned_To__r.Name, CreatedDate ' +
            'FROM Ticket__c';

        if (!clauses.isEmpty()) {
            query += ' WHERE ' + String.join(clauses, ' AND ');
        }

        query += ' ORDER BY CreatedDate DESC LIMIT :MAX_ROWS';

        // createdBefore is treated as inclusive of the whole day on the client
        // side; left as-is here for simplicity in the clean-room sample.
        return Database.query(query);
    }

    /**
     * @description Applies a single status value to a set of tickets in bulk.
     *              Validates the target status against the field's picklist so
     *              an invalid value can't be written even if the UI is bypassed.
     * @param ticketIds Ids of the Ticket__c records to update.
     * @param newStatus The Status__c value to apply.
     * @return The number of records successfully updated.
     */
    @AuraEnabled
    public static Integer applyStatus(List<Id> ticketIds, String newStatus) {
        if (ticketIds == null || ticketIds.isEmpty()) {
            throw new AuraHandledException('No records were selected.');
        }
        if (String.isBlank(newStatus)) {
            throw new AuraHandledException('A target status is required.');
        }
        if (!getStatusValues().contains(newStatus)) {
            throw new AuraHandledException('Invalid status value: ' + newStatus);
        }

        // Build the update list without an extra SOQL query — we only need the
        // Id and the field we're changing.
        List<Ticket__c> toUpdate = new List<Ticket__c>();
        for (Id ticketId : new Set<Id>(ticketIds)) {
            toUpdate.add(new Ticket__c(Id = ticketId, Status__c = newStatus));
        }

        // Partial-success update so one bad row doesn't sink the whole batch;
        // surface a friendly error if nothing succeeded.
        List<Database.SaveResult> results = Database.update(toUpdate, false);

        Integer successCount = 0;
        List<String> errors = new List<String>();
        for (Database.SaveResult sr : results) {
            if (sr.isSuccess()) {
                successCount++;
            } else {
                for (Database.Error err : sr.getErrors()) {
                    errors.add(err.getMessage());
                }
            }
        }

        if (successCount == 0 && !errors.isEmpty()) {
            throw new AuraHandledException(
                'No records were updated. First error: ' + errors[0]
            );
        }

        return successCount;
    }

    /**
     * @description Returns the active picklist values for Ticket__c.Status__c,
     *              used to populate the bulk-action dropdown in the UI and to
     *              validate writes server-side.
     */
    @AuraEnabled(cacheable=true)
    public static List<String> getStatusValues() {
        return getPicklistValues(Ticket__c.Status__c);
    }

    /**
     * @description Returns the active picklist values for Ticket__c.Priority__c,
     *              used to populate the priority filter in the UI.
     */
    @AuraEnabled(cacheable=true)
    public static List<String> getPriorityValues() {
        return getPicklistValues(Ticket__c.Priority__c);
    }

    /**
     * @description Generic helper: returns active picklist values for a field.
     */
    private static List<String> getPicklistValues(Schema.SObjectField field) {
        List<String> values = new List<String>();
        for (Schema.PicklistEntry entry : field.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                values.add(entry.getValue());
            }
        }
        return values;
    }
}
