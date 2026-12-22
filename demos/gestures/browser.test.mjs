// Run inside the built preview module after mount.
const log = [];
const report = () => log.push(root.querySelector('[data-du-id=last]').textContent.trim().replace(/ +/g,' '));
const feed = root.querySelector('[data-du-refresh=feed]');
const pager = root.querySelector('[data-du-pager=deck]');
const button = feed.querySelector('button');
button.setPointerCapture = pager.setPointerCapture = () => {};
function drag(el) {
  for (const [type,x] of [['down',330],['move',55],['up',30]]) {
    el.dispatchEvent(new PointerEvent('pointer'+type,{pointerId:1,pointerType:'mouse',clientX:x,bubbles:true}));
  }
}
function pull(el) {
  for(const type of ['touchstart','touchmove','touchend']) {
    const e = new Event(type,{bubbles:true,cancelable:true});
    e.touches=[{clientX:100,clientY:type==='touchstart'?0:120}];
    el.dispatchEvent(e);
  }
}
button.click(); report();
drag(button);
button.dispatchEvent(new MouseEvent('click',{bubbles:true,detail:1}));
report();
feed.scrollTop=40; pull(feed); report();
feed.scrollTop=0; pull(feed); report();
pull(root.querySelector('.du-page-header')); report();
drag(feed); report();
document.title=log.join('|');
const art = root.querySelector('[data-du-id=art]');
art.setPointerCapture = () => {};
function finger(type,id,x,y) {
  art.dispatchEvent(new PointerEvent('pointer'+type, {
    pointerId:id, pointerType:'touch', clientX:x, clientY:y, bubbles:true
  }));
}
finger('down',1,80,100);
finger('down',2,180,100);
finger('move',2,250,160);
finger('up',2,250,160);
finger('up',1,80,100);
report();
for (const [x,y] of [[230,100],[80,200],[181,101]]) {
  finger("down",1,80,100); finger("down",2,180,100);
  finger("move",2,x,y); finger("up",2,x,y); finger("up",1,80,100);
  report();
}
const expected = '#1 Button|#2 Drag|#2 Drag|#3 Feed refresh|#4 Page refresh|#5 Canvas|#7 Rotate|#8 Pinch|#9 Rotate|#9 Rotate';
document.title = (log.join('|') === expected ? 'PASS ' : 'FAIL ') + log.join('|');
