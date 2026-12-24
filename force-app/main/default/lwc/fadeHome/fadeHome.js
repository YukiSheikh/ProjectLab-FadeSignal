import { LightningElement } from 'lwc';

export default class FadeHome extends LightningElement {
    // Refresh the scorecard shortly after any action in the list (mark contacted, dismiss...).
    handleChange() {
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => {
            const sc = this.template.querySelector('c-fade-scorecard');
            if (sc) sc.refresh();
        }, 1500);
    }
}
