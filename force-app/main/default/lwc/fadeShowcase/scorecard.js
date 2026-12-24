// Replays a visitor's clicks on top of the live scorecard, using the same rules as
// FadeScorecardService.compute. Nothing here is sent back to Salesforce.
const DAYS = 7;

/** What one signal adds to the scorecard. */
function part({ status, risk, daysSince, daysToContact }) {
    const open = status === 'New' || status === 'Contacted';
    const contacted = daysToContact !== null && daysToContact !== undefined;
    const due = status !== 'Dismissed' && (contacted || daysSince >= DAYS);
    return {
        openSignals: open ? 1 : 0,
        openRevenueAtRisk: open ? risk : 0,
        awaitingTouch: status === 'New' ? 1 : 0,
        dueForTouch: due ? 1 : 0,
        touchedWithin7: due && contacted && daysToContact <= DAYS ? 1 : 0,
        stabilized: status === 'Stabilized' ? 1 : 0,
        revenueKept: status === 'Stabilized' ? risk : 0,
        dismissed: status === 'Dismissed' ? 1 : 0
    };
}

export function signalOf(account, override) {
    const daysSince = account.daysSinceDetected || 0;
    const original = {
        status: account.status,
        risk: account.revenueAtRisk || 0,
        daysSince,
        daysToContact: account.daysToContact
    };
    if (!override) return original;
    const contacted = original.daysToContact ?? (override.contacted ? daysSince : null);
    return { ...original, status: override.status, daysToContact: contacted };
}

export function replay(scorecard, accounts, overrides) {
    const result = { ...scorecard };
    accounts
        .filter((a) => a.flagged && overrides[a.name])
        .forEach((a) => {
            const before = part(signalOf(a));
            const after = part(signalOf(a, overrides[a.name]));
            Object.keys(after).forEach((k) => {
                result[k] += after[k] - before[k];
            });
        });
    result.touchedWithin7Pct = result.dueForTouch > 0 ? Math.round((100 * result.touchedWithin7) / result.dueForTouch) : null;
    return result;
}
