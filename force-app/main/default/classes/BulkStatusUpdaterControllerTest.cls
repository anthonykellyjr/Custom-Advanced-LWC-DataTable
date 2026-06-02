/**
 * @description Test coverage for BulkStatusUpdaterController.
 *
 * Covers: empty/null filters, each individual filter, combined filters,
 * bulk update happy path, bulk volume (200 records), and the validation
 * guards (empty selection, blank status, invalid status value).
 */
@isTest
private class BulkStatusUpdaterControllerTest {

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

    @isTest
    static void searchWithNoFiltersReturnsAll() {
        makeTickets(5);

        Test.startTest();
        List<Ticket__c> results =
            BulkStatusUpdaterController.searchTickets(null);
        Test.stopTest();

        System.assertEquals(5, results.size(),
            'Null filters should return all tickets.');
    }

    @isTest
    static void searchByStatusFiltersCorrectly() {
        makeTickets(6); // 3 New, 3 In Progress

        BulkStatusUpdaterController.SearchFilters f =
            new BulkStatusUpdaterController.SearchFilters();
        f.status = 'New';

        Test.startTest();
        List<Ticket__c> results =
            BulkStatusUpdaterController.searchTickets(f);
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

        BulkStatusUpdaterController.SearchFilters f =
            new BulkStatusUpdaterController.SearchFilters();
        f.searchTerm = 'Billing';

        Test.startTest();
        List<Ticket__c> results =
            BulkStatusUpdaterController.searchTickets(f);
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

        BulkStatusUpdaterController.SearchFilters f =
            new BulkStatusUpdaterController.SearchFilters();
        f.priority = 'High';
        f.createdAfter = Date.today().addDays(-1);
        f.createdBefore = Date.today().addDays(1);

        Test.startTest();
        List<Ticket__c> results =
            BulkStatusUpdaterController.searchTickets(f);
        Test.stopTest();

        for (Ticket__c t : results) {
            System.assertEquals('High', t.Priority__c, 'Priority filter failed.');
        }
    }

    @isTest
    static void applyStatusUpdatesSelectedRecords() {
        List<Ticket__c> tickets = makeTickets(4);
        List<Id> ids = new List<Id>();
        for (Ticket__c t : tickets) {
            ids.add(t.Id);
        }

        Test.startTest();
        Integer updated =
            BulkStatusUpdaterController.applyStatus(ids, 'Closed');
        Test.stopTest();

        System.assertEquals(4, updated, 'All selected records should update.');
        for (Ticket__c t : [SELECT Status__c FROM Ticket__c WHERE Id IN :ids]) {
            System.assertEquals('Closed', t.Status__c,
                'Status should be updated to Closed.');
        }
    }

    @isTest
    static void applyStatusHandlesBulkVolume() {
        List<Ticket__c> tickets = makeTickets(200);
        List<Id> ids = new List<Id>();
        for (Ticket__c t : tickets) {
            ids.add(t.Id);
        }

        Test.startTest();
        Integer updated =
            BulkStatusUpdaterController.applyStatus(ids, 'Closed');
        Test.stopTest();

        System.assertEquals(200, updated, 'Should bulk-update 200 records.');
    }

    @isTest
    static void applyStatusRejectsEmptySelection() {
        Boolean threw = false;
        Test.startTest();
        try {
            BulkStatusUpdaterController.applyStatus(new List<Id>(), 'Closed');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Empty selection should throw.');
    }

    @isTest
    static void applyStatusRejectsBlankStatus() {
        List<Ticket__c> tickets = makeTickets(1);
        Boolean threw = false;
        Test.startTest();
        try {
            BulkStatusUpdaterController.applyStatus(
                new List<Id>{ tickets[0].Id }, '');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Blank status should throw.');
    }

    @isTest
    static void applyStatusRejectsInvalidValue() {
        List<Ticket__c> tickets = makeTickets(1);
        Boolean threw = false;
        Test.startTest();
        try {
            BulkStatusUpdaterController.applyStatus(
                new List<Id>{ tickets[0].Id }, 'NotARealStatus');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Invalid status value should throw.');
    }

    @isTest
    static void picklistHelpersReturnValues() {
        Test.startTest();
        List<String> statuses = BulkStatusUpdaterController.getStatusValues();
        List<String> priorities = BulkStatusUpdaterController.getPriorityValues();
        Test.stopTest();

        System.assert(!statuses.isEmpty(), 'Status picklist should not be empty.');
        System.assert(!priorities.isEmpty(), 'Priority picklist should not be empty.');
    }
}
