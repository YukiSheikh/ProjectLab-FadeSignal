import { LightningElement, api } from 'lwc';
import getScorecard from '@salesforce/apex/FadeScorecardService.getScorecard';

const money = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', notation: 'compact', maximumFractionDigits: 1 });

export default class FadeScorecard extends LightningElement {
    sc;
    error;

    connectedCallback() {
        this.refresh();
    }

    @api
    async refresh() {
        try {
            this.sc = await getScorecard();
            this.error = undefined;
        } catch (e) {
            this.error = e?.body?.message || 'Could not load the scorecard.';
        }
    }

    get ready() {
        return !!this.sc;
    }
    get openRisk() {
        return money.format(this.sc.openRevenueAtRisk || 0);
    }
    get kept() {
        return money.format(this.sc.revenueKept || 0);
    }
    get touchPct() {
        return this.sc.touchedWithin7Pct == null ? 'n/a' : `${this.sc.touchedWithin7Pct}%`;
    }
    get touchClass() {
        const p = this.sc.touchedWithin7Pct;
        return p != null && p >= 70 ? 'value good' : 'value warn';
    }
    get avgDays() {
        return this.sc.avgDaysToTouch == null ? 'n/a' : `${this.sc.avgDaysToTouch} days`;
    }
    get falseAlarm() {
        return `${this.sc.dismissed} of ${this.sc.totalSignals}`;
    }
}
