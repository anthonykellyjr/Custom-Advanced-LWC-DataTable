/**
 * @description Test coverage for BulkRecordUpdaterController.
 *
 * Covers: empty/null filters, each individual filter, combined filters,
 * generic bulk update happy paths (Status AND Priority, proving the field is
 * not hardcoded), bulk volume (200 records), the validation guards (empty
 * selection, blank field, unknown field, blank/invalid picklist value), and
 * the field/value metadata helpers.
 */
@isTest
private class BulkRecordUpdaterControllerTest {

    /**
     * @description Creates n Ticket__c records with a spread of values so the
     *              filter tests have something to bite on.
     */
    private static List<Ticket__c> makeTickets(Integer n) {
        List<Ticket__c> tickets = new List<Ticket__c>();
        for (Integer i = 0; i < n; i++) {
            tickets.add(new Ticket__c(
                Subject__c = (Math.mod(i, 2) == 0) ? 'Login issue ' + i : 'Billing question ' + i,
                Status__c  = (Math.mod(i, 2) == 0) ? 'New' : 'In Progress',
                Priority__c = (Math.mod(i, 3) == 0) ? 'High' : 'Low'
            ));
        }
        insert tickets;
        return tickets;
    }

    private static List<Id> idsOf(List<Ticket__c> tickets) {
        List<Id> ids = new List<Id>();
        for (Ticket__c t : tickets) {
            ids.add(t.Id);
        }
        return ids;
    }

    // ---- search ----

    @isTest
    static void searchWithNoFiltersReturnsAll() {
        makeTickets(5);

        Test.startTest();
        List<Ticket__c> results =
            BulkRecordUpdaterController.searchTickets(null);
        Test.stopTest();

        System.assertEquals(5, results.size(),
            'Null filters should return all tickets.');
    }

    @isTest
    static void searchByStatusFiltersCorrectly() {
        makeTickets(6); // 3 New, 3 In Progress

        BulkRecordUpdaterController.SearchFilters f =
            new BulkRecordUpdaterController.SearchFilters();
        f.status = 'New';

        Test.startTest();
        List<Ticket__c> results =
            BulkRecordUpdaterController.searchTickets(f);
        Test.stopTest();

        System.assertEquals(3, results.size(),
            'Should return only New tickets.');
        for (Ticket__c t : results) {
            System.assertEquals('New', t.Status__c, 'Unexpected status in results.');
        }
    }

    @isTest
    static void searchBySearchTermMatchesNameOrSubject() {
        makeTickets(6); // half "Login issue", half "Billing question"

        BulkRecordUpdaterController.SearchFilters f =
            new BulkRecordUpdaterController.SearchFilters();
        f.searchTerm = 'Billing';

        Test.startTest();
        List<Ticket__c> results =
            BulkRecordUpdaterController.searchTickets(f);
        Test.stopTest();

        System.assert(!results.isEmpty(), 'Search term should match some rows.');
        for (Ticket__c t : results) {
            System.assert(t.Subject__c.contains('Billing'),
                'Subject should contain the search term.');
        }
    }

    @isTest
    static void searchByPriorityAndDateRange() {
        makeTickets(9);

        BulkRecordUpdaterController.SearchFilters f =
            new BulkRecordUpdaterController.SearchFilters();
        f.priority = 'High';
        f.createdAfter = Date.today().addDays(-1);
        f.createdBefore = Date.today().addDays(1);

        Test.startTest();
        List<Ticket__c> results =
            BulkRecordUpdaterController.searchTickets(f);
        Test.stopTest();

        for (Ticket__c t : results) {
            System.assertEquals('High', t.Priority__c, 'Priority filter failed.');
        }
    }

    // ---- generic bulk update ----

    @isTest
    static void applyFieldUpdateUpdatesStatus() {
        List<Ticket__c> tickets = makeTickets(4);
        List<Id> ids = idsOf(tickets);

        Test.startTest();
        Integer updated =
            BulkRecordUpdaterController.applyFieldUpdate(ids, 'Status__c', 'Closed');
        Test.stopTest();

        System.assertEquals(4, updated, 'All selected records should update.');
        for (Ticket__c t : [SELECT Status__c FROM Ticket__c WHERE Id IN :ids]) {
            System.assertEquals('Closed', t.Status__c,
                'Status should be updated to Closed.');
        }
    }

    @isTest
    static void applyFieldUpdateUpdatesPriority() {
        // Proves the update target is not hardcoded to Status — a different
        // picklist field flows through the same generic path.
        List<Ticket__c> tickets = makeTickets(3);
        List<Id> ids = idsOf(tickets);

        Test.startTest();
        Integer updated =
            BulkRecordUpdaterController.applyFieldUpdate(ids, 'Priority__c', 'Medium');
        Test.stopTest();

        System.assertEquals(3, updated, 'All selected records should update.');
        for (Ticket__c t : [SELECT Priority__c FROM Ticket__c WHERE Id IN :ids]) {
            System.assertEquals('Medium', t.Priority__c,
                'Priority should be updated to Medium.');
        }
    }

    @isTest
    static void applyFieldUpdateHandlesBulkVolume() {
        List<Ticket__c> tickets = makeTickets(200);
        List<Id> ids = idsOf(tickets);

        Test.startTest();
        Integer updated =
            BulkRecordUpdaterController.applyFieldUpdate(ids, 'Status__c', 'Closed');
        Test.stopTest();

        System.assertEquals(200, updated, 'Should bulk-update 200 records.');
    }

    @isTest
    static void applyFieldUpdateRejectsEmptySelection() {
        Boolean threw = false;
        Test.startTest();
        try {
            BulkRecordUpdaterController.applyFieldUpdate(new List<Id>(), 'Status__c', 'Closed');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Empty selection should throw.');
    }

    @isTest
    static void applyFieldUpdateRejectsBlankField() {
        List<Ticket__c> tickets = makeTickets(1);
        Boolean threw = false;
        Test.startTest();
        try {
            BulkRecordUpdaterController.applyFieldUpdate(idsOf(tickets), '', 'Closed');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Blank field should throw.');
    }

    @isTest
    static void applyFieldUpdateRejectsUnknownField() {
        List<Ticket__c> tickets = makeTickets(1);
        Boolean threw = false;
        Test.startTest();
        try {
            BulkRecordUpdaterController.applyFieldUpdate(
                idsOf(tickets), 'NotAReal__c', 'whatever');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Unknown field should throw.');
    }

    @isTest
    static void applyFieldUpdateRejectsBlankPicklistValue() {
        List<Ticket__c> tickets = makeTickets(1);
        Boolean threw = false;
        Test.startTest();
        try {
            BulkRecordUpdaterController.applyFieldUpdate(idsOf(tickets), 'Status__c', '');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Blank picklist value should throw.');
    }

    @isTest
    static void applyFieldUpdateRejectsInvalidPicklistValue() {
        List<Ticket__c> tickets = makeTickets(1);
        Boolean threw = false;
        Test.startTest();
        try {
            BulkRecordUpdaterController.applyFieldUpdate(
                idsOf(tickets), 'Status__c', 'NotARealStatus');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Invalid picklist value should throw.');
    }

    // ---- metadata helpers ----

    @isTest
    static void getEditableFieldsReturnsPicklistFields() {
        Test.startTest();
        List<Map<String, String>> fields =
            BulkRecordUpdaterController.getEditableFields();
        Test.stopTest();

        System.assert(!fields.isEmpty(), 'Should return at least one editable field.');
        Set<String> apiNames = new Set<String>();
        for (Map<String, String> f : fields) {
            apiNames.add(f.get('value'));
        }
        System.assert(apiNames.contains('Status__c'),
            'Status__c should be an editable picklist field.');
        System.assert(apiNames.contains('Priority__c'),
            'Priority__c should be an editable picklist field.');
    }

    @isTest
    static void getFieldValuesReturnsPicklistEntries() {
        Test.startTest();
        List<String> statuses = BulkRecordUpdaterController.getFieldValues('Status__c');
        List<String> priorities = BulkRecordUpdaterController.getFieldValues('Priority__c');
        List<String> empty = BulkRecordUpdaterController.getFieldValues('');
        Test.stopTest();

        System.assert(statuses.contains('New'), 'Status values should include New.');
        System.assert(priorities.contains('High'), 'Priority values should include High.');
        System.assert(empty.isEmpty(), 'Blank field name should return an empty list.');
    }
}
