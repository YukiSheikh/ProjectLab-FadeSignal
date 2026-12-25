import { LightningElement, api } from 'lwc';
import ask from '@salesforce/apex/FadeAssistantChat.ask';

const NAME = 'FadeSignal Assistant';
const IDEAS = ['Which accounts should I call this week?', 'Why is my top account declining?', 'Draft an email to my top account'];
const ON_RECORD = ['Why is this account declining?', 'Draft an email to this customer', 'Give me a call plan'];
export default class FadeAssistant extends LightningElement {
    @api recordId; items = []; text = ''; busy = false; session = null; count = 0;
    get started() { return this.items.length > 0; } get notReady() { return this.busy || !this.text.trim(); }
    get chips() { return this.recordId ? ON_RECORD : IDEAS; }
    add(who, text, more = {}) { const key = String(this.count++); this.items = [...this.items, { key, css: `say ${who}`, who: who === 'me' ? 'You' : NAME, lines: text.replace(/\*\*/g, '').split('\n').filter((l) => l.trim()).map((l, i) => ({ key: `${key}-${i}`, text: l.trim() })), ...more }]; }
    setText(e) { this.text = e.target.value; }
    onKey(e) { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); this.send(); } }
    pick(e) { this.text = e.currentTarget.dataset.q; this.send(); }
    restart() { this.items = []; this.session = null; }
    renderedCallback() { const log = this.template.querySelector('.log'); if (log && this.seen !== this.items.length + String(this.busy)) { this.seen = this.items.length + String(this.busy); log.scrollTop = log.scrollHeight; } }
    fail(e) { this.add('bot', (e && e.body && e.body.message) || 'Something went wrong. Please try again.'); }
    async send() {
        const message = this.text.trim(); if (!message || this.busy) return; this.text = ''; const box = this.template.querySelector('textarea'); if (box) box.value = ''; this.add('me', message); this.busy = true;
        try { const r = await ask({ message, session: this.session, accountId: this.recordId || null }); this.session = r.session; this.add('bot', r.text); } catch (e) { this.fail(e); } finally { this.busy = false; }
    }
}
