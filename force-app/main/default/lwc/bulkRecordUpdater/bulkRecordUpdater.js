import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import searchTickets from '@salesforce/apex/BulkRecordUpdaterController.searchTickets';
import applyStatus from '@salesforce/apex/BulkRecordUpdaterController.applyStatus';
import getStatusValues from '@salesforce/apex/BulkRecordUpdaterController.getStatusValues';
import getPriorityValues from '@salesforce/apex/BulkRecordUpdaterController.getPriorityValues';

const COLUMNS = [
    { label: 'Ticket', fieldName: 'Name', type: 'text', sortable: true },
    { label: 'Subject', fieldName: 'Subject__c', type: 'text', wrapText: true },
    { label: 'Status', fieldName: 'Status__c', type: 'text', sortable: true },
    { label: 'Priority', fieldName: 'Priority__c', type: 'text', sortable: true },
    { label: 'Assigned To', fieldName: 'assignedToName', type: 'text' },
    { label: 'Created', fieldName: 'CreatedDate', type: 'date', sortable: true }
];

export default class BulkRecordUpdater extends LightningElement {
    columns = COLUMNS;

    @track filters = {
        searchTerm: '',
        status: '',
        priority: '',
        createdAfter: null,
        createdBefore: null
    };

    @track rows = [];
    @track selectedRowIds = [];

    statusOptions = [];
    priorityOptions = [];
    pendingStatus = '';
    isLoading = false;

    // ---- lifecycle ----
    connectedCallback() {
        this.loadPicklists();
        this.runSearch();
    }

    async loadPicklists() {
        try {
            const [statuses, priorities] = await Promise.all([
                getStatusValues(),
                getPriorityValues()
            ]);
            this.statusOptions = statuses.map((v) => ({ label: v, value: v }));
            this.priorityOptions = priorities.map((v) => ({ label: v, value: v }));
        } catch (e) {
            this.toastError('Could not load picklist values', e);
        }
    }

    // ---- getters ----
    get hasRows() {
        return this.rows && this.rows.length > 0;
    }
    get hasSelection() {
        return this.selectedRowIds.length > 0;
    }
    get selectedCount() {
        return this.selectedRowIds.length;
    }
    get applyDisabled() {
        return !this.pendingStatus || this.selectedRowIds.length === 0;
    }

    // ---- filter handlers ----
    handleFilterChange(event) {
        const field = event.target.dataset.field;
        this.filters = { ...this.filters, [field]: event.target.value };
    }

    handleSearch() {
        this.runSearch();
    }

    handleClear() {
        this.filters = {
            searchTerm: '',
            status: '',
            priority: '',
            createdAfter: null,
            createdBefore: null
        };
        this.selectedRowIds = [];
        this.runSearch();
    }

    async runSearch() {
        this.isLoading = true;
        try {
            const data = await searchTickets({ filters: this.filters });
            // Flatten the relationship field for display in the datatable.
            this.rows = data.map((r) => ({
                ...r,
                assignedToName: r.Assigned_To__r ? r.Assigned_To__r.Name : ''
            }));
            // Drop any selections that are no longer in the result set.
            const presentIds = new Set(this.rows.map((r) => r.Id));
            this.selectedRowIds = this.selectedRowIds.filter((id) =>
                presentIds.has(id)
            );
        } catch (e) {
            this.toastError('Search failed', e);
            this.rows = [];
        } finally {
            this.isLoading = false;
        }
    }

    // ---- selection + bulk apply ----
    handleRowSelection(event) {
        this.selectedRowIds = event.detail.selectedRows.map((r) => r.Id);
    }

    handlePendingStatusChange(event) {
        this.pendingStatus = event.detail.value;
    }

    async handleApply() {
        this.isLoading = true;
        try {
            const count = await applyStatus({
                ticketIds: this.selectedRowIds,
                newStatus: this.pendingStatus
            });
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Success',
                    message: `${count} record(s) updated to "${this.pendingStatus}".`,
                    variant: 'success'
                })
            );
            this.selectedRowIds = [];
            this.pendingStatus = '';
            await this.runSearch();
        } catch (e) {
            this.toastError('Bulk update failed', e);
        } finally {
            this.isLoading = false;
        }
    }

    // ---- util ----
    toastError(title, error) {
        const message =
            error && error.body && error.body.message
                ? error.body.message
                : 'Unknown error';
        this.dispatchEvent(
            new ShowToastEvent({ title, message, variant: 'error' })
        );
    }
}
