/*
 * Seeds the scratch org with sample Ticket__c records for the demo.
 * Idempotent: clears any existing tickets first, so it's safe to re-run.
 * Records are assigned to the running user so the "Assigned To" column shows
 * a real name (Assigned_To__c is a Lookup to User).
 */
delete [SELECT Id FROM Ticket__c];

List<String> statuses   = new List<String>{ 'New', 'In Progress', 'On Hold', 'Closed' };
List<String> priorities = new List<String>{ 'Low', 'Medium', 'High' };
List<String> subjects   = new List<String>{
    'Login fails with SSO',
    'Billing discrepancy on invoice',
    'Password reset email not received',
    'Feature request: dark mode',
    'API rate-limit errors during sync',
    'Mobile app crash on file upload',
    'Scheduled report export timing out',
    'Permission set missing object access'
};

Id runningUser = UserInfo.getUserId();
List<Ticket__c> tickets = new List<Ticket__c>();
for (Integer i = 0; i < 60; i++) {
    tickets.add(new Ticket__c(
        Subject__c     = subjects[Math.mod(i, subjects.size())] + ' #' + (i + 1),
        Status__c      = statuses[Math.mod(i, statuses.size())],
        Priority__c    = priorities[Math.mod(i, priorities.size())],
        Assigned_To__c = runningUser
    ));
}
insert tickets;
System.debug('Seeded ' + tickets.size() + ' Ticket__c records.');
