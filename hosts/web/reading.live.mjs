// This module body runs inside the built journal entry. Both browser profiles
// use the same public command path and the same release bundle.
async function measureLive() {
  const frame = () => new Promise(resolve => requestAnimationFrame(resolve));
  const p95 = xs => [...xs].sort((a, b) => a - b)[Math.ceil(xs.length * 0.95) - 1];
  const root = document.getElementById('app');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const intervals = [], updates = [], starts = [], opacity = [], metricOpacity = [];
  const rowAnimations = [], rowOpacity = [];
  let peak = 0;
  const check = (condition, message) => { if (!condition) throw new Error(message); };
  const toggle = root.querySelector('[data-du-id="progress"]');
  const log = root.querySelector('[data-du-id="log"]');
  const title = root.querySelector('[data-du-id="reading"]');
  const [goal, entries, progress] = ['stats-value-0', 'stats-value-1', 'stats-value-2'].map(id => root.querySelector('[data-du-id="' + id + '"]'));
  log.focus();
  await frame();
  let previous = await frame();
  const start = previous;
  for (let i = 0; i < 40; i++) {
    let now = previous;
    while (now < start + (i + 1) * 100) {
      now = await frame();
      intervals.push(now - previous);
      previous = now;
    }
    if (i) {
      opacity.push(Number(getComputedStyle(title).opacity));
      metricOpacity.push(Number(getComputedStyle(progress).opacity));
      rowOpacity.push(Number(getComputedStyle(root.querySelector('.du-grid:last-child .du-row')).opacity));
    }
    const before = performance.now();
    starts.push(before);
    const state = journal.command({ cmd: 'state' });
    const response = journal.command({ cmd: 'activate', id: 'log', rev: state.rev });
    void root.offsetHeight;
    updates.push(performance.now() - before);
    check(response.ok && core.getViewModel().entries === i + 1, 'lost activation');
    check(title.isConnected && title.textContent === (i + 1) * 10 + ' pages', 'stale headline');
    check(goal.isConnected && !goal.getAnimations().length, 'unchanged goal animated');
    check(entries.isConnected && entries.textContent === String(i + 1), 'stale entries');
    check(progress.isConnected && progress.textContent === Math.floor((i + 1)*100/3)+'%', 'stale progress');
    const recent = root.querySelectorAll('.du-grid:last-child .du-row');
    check(recent.length === Math.min(3, i + 1), 'recent rows');
    rowAnimations.push([...recent].filter(row => row.getAnimations().some(a => a.id === 'du-reveal')).length);
    check(root.querySelector('[data-du-id="progress"]') === toggle, 'unrelated section replaced');
    check(document.activeElement === log, 'log button lost focus');
    peak = Math.max(peak, root.getAnimations({ subtree: true }).length);
  }
  await new Promise(resolve => setTimeout(resolve, 350));
  await frame();
  check(!root.getAnimations({ subtree: true }).length, 'animations did not settle');
  check(reduced ? peak === 0 : peak > 0, 'motion preference');
  check(peak <= 9, 'animations accumulated');
  const opacityMedian = [...opacity].sort((a, b) => a - b)[Math.floor(opacity.length / 2)];
  const metricMedian = [...metricOpacity].sort((a,b) => a-b)[Math.floor(metricOpacity.length/2)];
  const rowMedian = [...rowOpacity].sort((a,b) => a-b)[Math.floor(rowOpacity.length/2)];
  check(opacityMedian === 1 && metricMedian === 1, 'repeated updates kept a value faded');
  return {
    ok: true, engine: navigator.userAgent, reduced, count: updates.length, peak,
    updateP95: p95(updates), intervalP95: p95(intervals), opacityMedian, metricMedian,
    rowMedian, animatedRowUpdates: rowAnimations.filter(Boolean).length,
    raw: { starts, intervals, updates, opacity, metricOpacity, rowAnimations, rowOpacity },
  };
}
measureLive().catch(e => ({ ok: false, error: String(e) })).then(report =>
  fetch('/result', { method: 'POST', body: JSON.stringify(report) })
);
