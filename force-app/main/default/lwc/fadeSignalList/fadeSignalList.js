import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getOpenSignals from '@salesforce/apex/FadeSignalService.getOpenSignals';
import setStatus from '@salesforce/apex/FadeSignalService.setStatus';
import buildBrief from '@salesforce/apex/FadeSignalService.buildBrief';
import { sparkline } from 'c/fadeSpark';


const money = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 });

export default class FadeSignalList extends NavigationMixin(LightningElement) {
    @track rows = [];
    loading = true;
    error;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.loading = true;
        try {
            const data = await getOpenSignals({ maxRows: 25 });
            this.rows = data.map((s, i) => {
                const spark = sparkline(s.trend, s.baseline);
                return {
                    ...s,
                    rank: i + 1,
                    pctLabel: `-${Math.round(s.declinePct)}%`,
                    weeksLabel: `${s.weeksDeclining} weeks below normal`,
                    riskLabel: money.format(s.revenueAtRisk || 0),
                    linePath: spark.line,
                    basePath: spark.base,
                    isContacted: s.status === 'Contacted',
                    statusClass: s.status === 'Contacted' ? 'pill pill-contacted' : 'pill pill-new',
                    brief: null,
                    briefOpen: false,
                    briefLabel: 'Show brief'
                };
            });
            this.error = undefined;
        } catch (e) {
            this.error = e?.body?.message || 'Could not load signals.';
        } finally {
            this.loading = false;
        }
    }

    get hasRows() {
        return this.rows.length > 0;
    }
    get showEmpty() {
        return !this.loading && !this.error && this.rows.length === 0;
    }
    get totalRisk() {
        return money.format(this.rows.reduce((t, r) => t + (r.revenueAtRisk || 0), 0));
    }
    get headline() {
        const n = this.rows.length;
        return n === 1 ? '1 account needs you this week' : `${n} accounts need you this week`;
    }

    find(id) {
        return this.rows.find((r) => r.signalId === id);
    }

    openAccount(evt) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: evt.currentTarget.dataset.account, actionName: 'view' }
        });
    }

    async toggleBrief(evt) {
        const row = this.find(evt.currentTarget.dataset.id);
        if (!row) return;
        if (!row.brief) {
            row.brief = await buildBrief({ accountId: row.accountId });
        }
        row.briefOpen = !row.briefOpen;
        row.briefLabel = row.briefOpen ? 'Hide brief' : 'Show brief';
        this.rows = [...this.rows];
    }

    async mark(evt) {
        const { id, status } = evt.currentTarget.dataset;
        try {
            await setStatus({ signalId: id, status });
            this.dispatchEvent(new ShowToastEvent({ title: `Marked ${status.toLowerCase()}`, variant: 'success' }));
            await this.load();
        } catch (e) {
            this.dispatchEvent(new ShowToastEvent({ title: 'Update failed', message: e?.body?.message, variant: 'error' }));
        }
    }
}
