import { LightningElement, wire } from 'lwc';
import getShowcase from '@salesforce/apex/FadeSignalShowcase.getShowcase';
import { sparkline } from 'c/fadeSpark';
import { CONVERSATIONS, RECORDED_ON } from './conversation';
import { replay, signalOf } from './scorecard';

const money = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', notation: 'compact', maximumFractionDigits: 0 });
const day = new Intl.DateTimeFormat('en-US', { month: 'long', day: 'numeric', year: 'numeric', timeZone: 'UTC' });
const asDate = (iso) => (iso ? day.format(new Date(`${iso}T00:00:00Z`)) : '');

const MESSAGES = {
    Contacted: (n) => `${n} is marked contacted. The 7-day contact rate above now includes it.`,
    Stabilized: (n) => `${n} is back to normal. Its revenue moved from at risk to kept.`,
    Dismissed: (n) => `${n} is dismissed as a false alarm. It no longer counts as revenue at risk.`,
    New: (n) => `${n} is back to where it started.`
};

export default class FadeShowcase extends LightningElement {
    data;
    error = false;
    selectedName;
    overrides = {}; // the visitor's clicks: kept in this page only
    questionIndex = 0;
    message = '';
    recordedOn = RECORDED_ON;

    @wire(getShowcase)
    wired({ data, error }) {
        if (data) {
            this.data = data;
            this.selectedName = data.accounts.length ? data.accounts[0].name : undefined;
        }
        this.error = !!error;
    }

    get loading() {
        return !this.data && !this.error;
    }

    get hasChanges() {
        return Object.keys(this.overrides).length > 0;
    }

    get metrics() {
        const s = replay(this.data.scorecard, this.data.accounts, this.overrides);
        return [
            { key: 'risk', value: money.format(s.openRevenueAtRisk), label: 'Revenue at risk, per year', note: `${s.openSignals} open accounts` },
            { key: 'wait', value: `${s.awaitingTouch}`, label: 'Waiting for a call', note: 'flagged, not contacted yet' },
            { key: 'touch', value: s.touchedWithin7Pct == null ? 'n/a' : `${s.touchedWithin7Pct}%`, label: 'Contacted within 7 days', note: `${s.touchedWithin7} of ${s.dueForTouch} accounts due a call` },
            { key: 'kept', value: money.format(s.revenueKept), label: 'Revenue kept, per year', note: `${s.stabilized} accounts recovered` },
            { key: 'false', value: `${s.dismissed} of ${s.totalSignals}`, label: 'False alarms', note: 'signals sellers dismissed' }
        ];
    }

    row(a) {
        const selected = a.name === this.selectedName;
        const status = a.flagged ? signalOf(a, this.overrides[a.name]).status : null;
        return {
            name: a.name,
            pressed: selected ? 'true' : 'false',
            rowClass: selected ? 'row selected' : 'row',
            drop: a.flagged ? `Down ${Math.round(a.declinePct)}%` : '',
            risk: a.flagged ? `${money.format(a.revenueAtRisk)} a year at risk` : '',
            status,
            pillClass: `pill pill-${(status || '').toLowerCase()}`
        };
    }

    get flagged() {
        return this.data.accounts.filter((a) => a.flagged).map((a) => this.row(a));
    }

    get quiet() {
        return this.data.accounts.filter((a) => !a.flagged).map((a) => this.row(a));
    }

    get callHeading() {
        const n = this.flagged.filter((r) => r.status === 'New').length;
        if (n === 0) return 'Everyone has been handled';
        return n === 1 ? '1 account to call this week' : `${n} accounts to call this week`;
    }

    get detail() {
        const a = this.data.accounts.find((x) => x.name === this.selectedName);
        if (!a) return null;
        const paths = sparkline(a.trend, a.baseline, 600, 180, true);
        const latest = a.trend.length ? Math.round(a.trend[a.trend.length - 1]) : 0;
        const normal = Math.round(a.baseline || 0);
        const { status, pillClass } = this.row(a);
        const talk = CONVERSATIONS[a.name];
        return {
            name: a.name,
            flagged: a.flagged,
            status,
            pillClass,
            line: paths.line,
            base: paths.base,
            lineClass: a.flagged ? 'line fading-line' : 'line',
            chartLabel: `Weekly orders for ${a.name}. Latest week ${latest}, normal level ${normal}.`,
            caption: `Weekly order lines, last 16 weeks, from zero. Normal (dashed) is about ${normal}. Latest week: ${latest}.`,
            verdict: a.flagged
                ? `Orders are about ${Math.round(a.declinePct)}% below normal, ${a.weeksDeclining} weeks in a row. That is about ${money.format(a.revenueAtRisk)} a year at risk.`
                : this.quietReason(a),
            context: a.context.map((text, i) => ({ key: `${i}`, text })),
            hasContext: a.context.length > 0,
            task: a.taskSubject ? { subject: a.taskSubject, meta: `${a.taskPriority} priority, due ${asDate(a.taskDue)}` } : null,
            canContact: status === 'New',
            canStabilize: status === 'Contacted',
            canDismiss: status === 'New' || status === 'Contacted',
            changed: !!this.overrides[a.name],
            questions: talk
                ? talk.map((t, i) => ({
                      key: `${i}`,
                      question: t.question,
                      pressed: i === this.questionIndex ? 'true' : 'false',
                      buttonClass: i === this.questionIndex ? 'ask asked' : 'ask'
                  }))
                : null,
            answer: talk ? talk[this.questionIndex].answer : null
        };
    }

    quietReason(a) {
        const last = a.trend[a.trend.length - 1];
        return a.baseline && last <= a.baseline * 0.8
            ? 'Not flagged. Orders dropped, but for under 3 weeks, so it could still be a normal dip.'
            : 'Not flagged. Orders are within the normal range.';
    }

    select(event) {
        this.selectedName = event.currentTarget.dataset.name;
        this.questionIndex = 0;
        this.message = '';
        // On a phone the details sit below the list, so bring them into view.
        if (window.matchMedia('(max-width: 52rem)').matches) {
            const calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
            this.template.querySelector('.detail').scrollIntoView({ behavior: calm ? 'auto' : 'smooth', block: 'start' });
        }
    }

    openReadme() {
        const calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        const about = this.template.querySelector('.about');
        if (about) about.scrollIntoView({ behavior: calm ? 'auto' : 'smooth', block: 'start' });
    }

    ask(event) {
        this.questionIndex = Number(event.currentTarget.dataset.key);
    }

    mark(event) {
        const { status } = event.currentTarget.dataset;
        const name = this.selectedName;
        const before = this.overrides[name];
        this.overrides = {
            ...this.overrides,
            [name]: { status, contacted: status === 'Contacted' || !!(before && before.contacted) }
        };
        this.message = MESSAGES[status](name);
    }

    undo() {
        const next = { ...this.overrides };
        delete next[this.selectedName];
        this.overrides = next;
        this.message = MESSAGES.New(this.selectedName);
    }

    reset() {
        this.overrides = {};
        this.message = 'The demo is back to where it started.';
    }
}
