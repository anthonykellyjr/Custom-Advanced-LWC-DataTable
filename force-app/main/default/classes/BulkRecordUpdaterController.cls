/**
 * @description Server-side controller for the bulkRecordUpdater LWC.
 *
 * Exposes a parameterized search over Ticket__c records and a generic bulk
 * field-update operation. The update target field is supplied at runtime, so
 * the same component can bulk-edit any updateable picklist field on the object
 * (Status, Priority, ...) rather than being hardwired to a single field. Both
 * paths are written to be governor-limit safe on large result sets.
 *
 * The search method intentionally builds a parameterized SOQL string from a
 * small, whitelisted set of filter inputs rather than accepting raw SOQL from
 * the client — this keeps the query injection-safe while still supporting a
 * flexible multi-parameter search UI.
 */
public with sharing class BulkRecordUpdaterController {

    // The object this component operates on. Centralized so the dynamic
    // describe/update logic below has a single source of truth.
    private static final String OBJECT_API = 'Ticket__c';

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
     * @description Applies a single value to one field across a set of records
     *              in bulk. The field is supplied at runtime, so this is not
     *              tied to any one field. Guards against non-updateable fields
     *              and (for picklists) invalid values so a bad write can't slip
     *              through even if the UI is bypassed.
     * @param recordIds    Ids of the Ticket__c records to update.
     * @param fieldApiName API name of the field to set (e.g. 'Status__c').
     * @param value        The value to apply to that field.
     * @return The number of records successfully updated.
     */
    @AuraEnabled
    public static Integer applyFieldUpdate(List<Id> recordIds, String fieldApiName, String value) {
        if (recordIds == null || recordIds.isEmpty()) {
            throw new AuraHandledException('No records were selected.');
        }
        if (String.isBlank(fieldApiName)) {
            throw new AuraHandledException('A target field is required.');
        }

        Schema.DescribeFieldResult field = describeField(fieldApiName);

        // Respect field-level security / writability — never update a field the
        // running user (or the schema) doesn't allow writing.
        if (!field.isUpdateable()) {
            throw new AuraHandledException('Field is not updateable: ' + fieldApiName);
        }

        // For picklist fields, validate the value against the live, active
        // picklist so an invalid value can't be persisted.
        if (field.getType() == Schema.DisplayType.Picklist) {
            if (String.isBlank(value)) {
                throw new AuraHandledException('A value is required.');
            }
            if (!activePicklistValues(field).contains(value)) {
                throw new AuraHandledException(
                    'Invalid value "' + value + '" for ' + field.getLabel() + '.'
                );
            }
        }

        // Build the update list dynamically — we only need the Id and the one
        // field we're changing, so no extra SOQL query.
        SObjectType type = Schema.getGlobalDescribe().get(OBJECT_API);
        List<SObject> toUpdate = new List<SObject>();
        for (Id recordId : new Set<Id>(recordIds)) {
            SObject record = type.newSObject();
            record.put('Id', recordId);
            record.put(fieldApiName, value);
            toUpdate.add(record);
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
     * @description Returns the object's updateable picklist fields as
     *              {label, value} entries, used to populate the "field to
     *              update" selector in the bulk-action bar. Discovered
     *              dynamically, so adding a new picklist field to the object
     *              makes it bulk-editable with no Apex change.
     */
    @AuraEnabled(cacheable=true)
    public static List<Map<String, String>> getEditableFields() {
        List<Map<String, String>> options = new List<Map<String, String>>();
        SObjectType type = Schema.getGlobalDescribe().get(OBJECT_API);
        for (Schema.SObjectField sof : type.getDescribe().fields.getMap().values()) {
            Schema.DescribeFieldResult dfr = sof.getDescribe();
            if (dfr.getType() == Schema.DisplayType.Picklist && dfr.isUpdateable()) {
                options.add(new Map<String, String>{
                    'label' => dfr.getLabel(),
                    'value' => dfr.getName()
                });
            }
        }
        return options;
    }

    /**
     * @description Returns the active picklist values for any field on the
     *              object, used to populate value dropdowns (both the search
     *              filters and the bulk-action value selector).
     * @param fieldApiName API name of the picklist field (e.g. 'Status__c').
     */
    @AuraEnabled(cacheable=true)
    public static List<String> getFieldValues(String fieldApiName) {
        if (String.isBlank(fieldApiName)) {
            return new List<String>();
        }
        return activePicklistValues(describeField(fieldApiName));
    }

    /**
     * @description Describes a field on OBJECT_API by API name, throwing a
     *              friendly error if the field doesn't exist.
     */
    private static Schema.DescribeFieldResult describeField(String fieldApiName) {
        SObjectType type = Schema.getGlobalDescribe().get(OBJECT_API);
        Map<String, Schema.SObjectField> fields = type.getDescribe().fields.getMap();
        Schema.SObjectField sof = fields.get(fieldApiName.toLowerCase());
        if (sof == null) {
            throw new AuraHandledException('Unknown field: ' + fieldApiName);
        }
        return sof.getDescribe();
    }

    /**
     * @description Generic helper: active picklist values for a described field.
     */
    private static List<String> activePicklistValues(Schema.DescribeFieldResult field) {
        List<String> values = new List<String>();
        for (Schema.PicklistEntry entry : field.getPicklistValues()) {
            if (entry.isActive()) {
                values.add(entry.getValue());
            }
        }
        return values;
    }
}
