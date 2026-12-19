// Appended only to the isolated, offline capture module by the CLI.
function visibleControls() {
  const visible = [];
  const clips = new Map();
  function clip(parent) {
    if (!parent || parent === document.documentElement) {
      return {left:0, top:0, right:innerWidth, bottom:innerHeight};
    }
    if (!clips.has(parent)) {
      const box = {...clip(parent.parentElement)};
      const style = getComputedStyle(parent);
      if (style.overflowX !== 'visible' || style.overflowY !== 'visible') {
        const rect = parent.getBoundingClientRect();
        if (style.overflowX !== 'visible') {
          box.left = Math.max(box.left, rect.left + parent.clientLeft);
          box.right = Math.min(box.right, rect.left + parent.clientLeft + parent.clientWidth);
        }
        if (style.overflowY !== 'visible') {
          box.top = Math.max(box.top, rect.top + parent.clientTop);
          box.bottom = Math.min(box.bottom, rect.top + parent.clientTop + parent.clientHeight);
        }
      }
      clips.set(parent, box);
    }
    return clips.get(parent);
  }
  const pickers = new Map();
  const owner = document.querySelector('.du-confirm[open]') ?? document.querySelector('.du-sheet:modal') ?? document;
  // Composed text has a slot ID for incremental updates but no hit target.
  for (const element of owner.querySelectorAll('[data-du-id]:not([data-du-node="text"])')) {
    const rect = element.getBoundingClientRect();
    const port = clip(element.parentElement);
    const x = Math.max(port.left, rect.left), y = Math.max(port.top, rect.top);
    const width = Math.min(port.right, rect.right) - x;
    const height = Math.min(port.bottom, rect.bottom) - y;
    if (width <= 0 || height <= 0) continue;
    const hit = document.elementFromPoint(x + width / 2, y + height / 2);
    if (!hit || !element.contains(hit)) continue;
    const id = element.dataset.duId;
    const enabled = !element.matches(':disabled');
    const picker = element.closest('.du-segments');
    if (picker) {
      // A single semantic picker has several native option buttons.
      const prior = pickers.get(picker);
      if (prior) {
        const right = Math.max(prior.x + prior.width, x + width);
        const bottom = Math.max(prior.y + prior.height, y + height);
        prior.x = Math.min(prior.x, x);
        prior.y = Math.min(prior.y, y);
        prior.width = right - prior.x;
        prior.height = bottom - prior.y;
        prior.enabled ||= enabled;
        continue;
      }
      const frame = {id,x,y,width,height,enabled};
      pickers.set(picker,frame);
      visible.push({element:picker,frame});
    } else {
      visible.push({element,frame:{id,x,y,width,height,enabled}});
    }
  }
  return visible;
}
function captureReport() {
  const taps = JSON.parse(frameElement.dataset.duTaps);
  if (!screen.inspect().ok) throw new Error('Missing semantic screen');
  for (const id of taps) {
    const matches = visibleControls().filter(({frame}) => frame.id === id);
    if (matches.length !== 1 || !matches[0].frame.enabled || !matches[0].element.matches('button')) {
      throw new Error('Expected one visible, enabled control named '+id);
    }
    const before = screen.inspect().rev;
    matches[0].element.click();
    if (screen.inspect().rev === before) throw new Error('No activation for '+id);
    for (const animation of document.getAnimations()) {
      // Keep indeterminate indicators running. Infinite animations have no finish time.
      if (Number.isFinite(animation.effect?.getComputedTiming().endTime)) animation.finish();
    }
  }
  const style = getComputedStyle(document.querySelector('.du-screen'));
  const safeArea = [style.paddingTop,style.paddingInlineStart,style.paddingBottom,style.paddingInlineEnd].map(parseFloat);
  const state = screen.command({cmd:'state'});
  if (!state.ok) throw new Error('No mounted screen after actions');
  return {ok:true, screen:state.screen, sheet:state.sheet, split:state.split === true,
    activations:taps.length, width:innerWidth, height:innerHeight,
    locale:document.documentElement.lang || navigator.language || '', rtl:style.direction === 'rtl',
    safe_area:safeArea, font_scale:parseFloat(getComputedStyle(document.documentElement).fontSize)/16,
    reduce_motion:matchMedia('(prefers-reduced-motion: reduce)').matches,
    scale:devicePixelRatio, dark:matchMedia('(prefers-color-scheme: dark)').matches,
    controls:visibleControls().map(({frame}) => frame)};
}
let result;
try {
  result = captureReport();
} catch (error) {
  result = {ok:false,error:String(error)};
}
const payload = new TextEncoder().encode(JSON.stringify(result));
frameElement.dataset.duReport = btoa(Array.from(payload, byte => String.fromCharCode(byte)).join(''));
