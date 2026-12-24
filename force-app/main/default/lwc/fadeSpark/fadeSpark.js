const W = 180;
const H = 44;

export function sparkline(trend, baseline, w = W, h = H, fromZero = false) {
    if (!trend || trend.length < 2) return { line: '', base: '' };
    const max = Math.max(...trend, baseline || 0) * 1.05;
    const min = fromZero ? 0 : Math.min(...trend) * 0.9;
    const span = max - min || 1;
    const x = (i) => ((i / (trend.length - 1)) * (w - 4) + 2).toFixed(1);
    const y = (v) => (h - 2 - ((v - min) / span) * (h - 4)).toFixed(1);
    const line = trend.map((v, i) => `${i === 0 ? 'M' : 'L'}${x(i)},${y(v)}`).join(' ');
    const base = baseline ? `M2,${y(baseline)} L${w - 2},${y(baseline)}` : '';
    return { line, base };
}
