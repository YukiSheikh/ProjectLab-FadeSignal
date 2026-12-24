import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getAccountView from '@salesforce/apex/FadeSignalService.getAccountView';
import setStatus from '@salesforce/apex/FadeSignalService.setStatus';
import buildBrief from '@salesforce/apex/FadeSignalService.buildBrief';
import { sparkline } from 'c/fadeSpark';

const money = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 });

export default class FadeSignalCard extends LightningElement {
    @api recordId;
    view;
    brief;
    loading = true;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.loading = true;
        try {
            this.view = await getAccountView({ accountId: this.recordId });
        } finally {
            this.loading = false;
        }
    }

    get hasTrend() {
        return this.view?.trend?.length > 1;
    }
    get hasSignal() {
        return !!this.view?.signalId;
    }
    get paths() {
        return sparkline(this.view?.trend, this.view?.baseline, 400, 90);
    }
    get linePath() {
        return this.paths.line;
    }
    get basePath() {
        return this.paths.base;
    }
    get lineClass() {
        return this.hasSignal ? 'line line-bad' : 'line line-ok';
    }
    get pctLabel() {
        return `-${Math.round(this.view.declinePct)}%`;
    }
    get riskLabel() {
        return money.format(this.view.revenueAtRisk || 0);
    }
    get title() {
        return this.hasSignal ? 'FadeSignal: needs a call this week' : 'FadeSignal: volume is normal';
    }

    async showBrief() {
        this.brief = await buildBrief({ accountId: this.recordId });
    }

    async mark(evt) {
        await setStatus({ signalId: this.view.signalId, status: evt.currentTarget.dataset.status });
        this.dispatchEvent(new ShowToastEvent({ title: 'Signal updated', variant: 'success' }));
        this.brief = null;
        await this.load();
    }
}
