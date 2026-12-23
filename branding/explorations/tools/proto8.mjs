import fs from 'node:fs';
import path from 'node:path';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const OUT = path.join(HERE, '..', 'build');

const INK='#0E1B2A', PAPER='#F4E7CE', AMBER='#FFB13B', VERM='#E2532A', BRASS='#E8A23C';
const H={x:21.5,y:32}, TOP=8, BOT=56, TIP=56, FLAT=34;
const D2R=Math.PI/180;
const B=[]; const push=(x,y)=>B.push([x,y]);
const cubic=(p0,p1,p2,p3,t)=>{const u=1-t;return[u*u*u*p0[0]+3*u*u*t*p1[0]+3*u*t*t*p2[0]+t*t*t*p3[0],u*u*u*p0[1]+3*u*u*t*p1[1]+3*u*t*t*p2[1]+t*t*t*p3[1]];};
for(let i=0;i<=10;i++) push(H.x+(FLAT-H.x)*i/10, TOP);
for(let i=0;i<=80;i++) push(...cubic([FLAT,TOP],[47,TOP],[TIP,17],[TIP,32],i/80));
for(let i=0;i<=80;i++) push(...cubic([TIP,32],[TIP,47],[47,BOT],[FLAT,BOT],i/80));
for(let i=0;i<=10;i++) push(FLAT-(FLAT-H.x)*i/10, BOT);
for(let i=0;i<=8;i++) push(H.x, BOT-(BOT-TOP)*i/8);
function rayHit(theta){const dx=Math.cos(theta), dy=Math.sin(theta); let best=-1; for(let i=0;i<B.length-1;i++){const [ax,ay]=B[i],[bx,by]=B[i+1]; const ex=bx-ax, ey=by-ay; const den=dx*ey-dy*ex; if(Math.abs(den)<1e-10)continue; const t=((ax-H.x)*ey-(ay-H.y)*ex)/den, u=((ax-H.x)*dy-(ay-H.y)*dx)/den; if(t>1e-4&&u>=-1e-6&&u<=1+1e-6&&t>best)best=t;} return best;}
const n=v=>Math.round(v*100)/100;
const P=(theta,t)=>{const p=[H.x+Math.cos(theta)*t,H.y+Math.sin(theta)*t];return n(p[0])+' '+n(p[1]);};
const deg=a=>a*D2R;
function fanWedgePaths(phi, cuts, cutHalf, inset=0){
  // returns {sector, cutPaths[]}
  let d='M'+H.x+' '+H.y;
  const steps=24;
  for(let i=0;i<=steps;i++){const a=(-phi+2*phi*i/steps)*D2R; d+='L'+P(a, rayHit(a)-inset);}
  d+='Z';
  const cutPaths=[];
  for(const c of cuts){const th=deg(c), a=deg(cutHalf); const t1=rayHit(th-a)-inset,t2=rayHit(th+a)-inset,tm=rayHit(th)-inset*.25; cutPaths.push('M'+H.x+' '+H.y+'L'+P(th-a,t1)+'Q'+P(th,tm*1.05)+' '+P(th+a,t2)+'Z');}
  return {sector:d, cutPaths};
}
function amberGrad(id){return '<radialGradient id="g'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="36"><stop offset="0" stop-color="#FFF6E2"/><stop offset=".16" stop-color="#FFE1A4"/><stop offset=".48" stop-color="#FFBE58"/><stop offset=".8" stop-color="'+AMBER+'"/><stop offset="1" stop-color="#F0992C"/></radialGradient>';}
function paperGrad(id){return '<radialGradient id="p'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="34"><stop offset="0" stop-color="#FFF8EA"/><stop offset=".3" stop-color="#F9EDD6"/><stop offset="1" stop-color="'+PAPER+'"/></radialGradient>';}
const cover=(fill=INK)=>'<rect x="8" y="6.8" width="13.5" height="50.4" rx="3.5" fill="'+fill+'"/>';
const pin=(fill,ring,r=2.4)=>'<circle cx="'+H.x+'" cy="'+H.y+'" r="'+(r+0.9)+'" fill="'+ring+'"/><circle cx="'+H.x+'" cy="'+H.y+'" r="'+r+'" fill="'+fill+'"/>';
const cleanBowl='M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21.5 56L21.5 8Z';
const ribbon='<path d="M10 57L13 57L13 63.5L11.5 62.2L10 63.5Z" fill="'+VERM+'"/>';
const boards=(back,front)=>'<rect x="7" y="6.5" width="10.2" height="51" rx="3.2" fill="'+back+'"/><rect x="17.95" y="9.5" width="3.9" height="45" rx="1.9" fill="'+front+'"/><rect x="17.2" y="11" width="0.75" height="42" rx=".37" fill="'+AMBER+'"/>';

const variants=[];
function add(name,desc,light,dark){variants.push({name,desc,light,dark});}

// Q1: 24°, 3 petals, single cover
{
  const id='q1';
  let defs=amberGrad(id);
  const {sector,cutPaths}=fanWedgePaths(24, [-8,8], 2.0);
  let fan='<path d="'+sector+'" fill="url(#g'+id+')"/>';
  for(const c of cutPaths) fan+='<path d="'+c+'" fill="'+INK+'"/>';
  let body=cover(INK)+'<path d="'+cleanBowl+'" fill="'+INK+'"/>'+fan+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+'<path d="'+cleanBowl+'" fill="'+PAPER+'"/>'+fan.replace(/fill="#0E1B2A"/g,'fill="'+INK+'"')+pin(BRASS,'#FFF3D8',2.2);
  add('Q1 · Open Folio ±24°, 3 pages','Closed ink D, 3 glowing pages fan open at the gutter; single cover',{defs,body},{defs,body:dark});
}
// Q2: 30°, 5 petals
{
  const id='q2';
  let defs=amberGrad(id);
  const {sector,cutPaths}=fanWedgePaths(30, [-18,-6,6,18], 1.5);
  let fan='<path d="'+sector+'" fill="url(#g'+id+')"/>';
  for(const c of cutPaths) fan+='<path d="'+c+'" fill="'+INK+'"/>';
  let body=cover(INK)+'<path d="'+cleanBowl+'" fill="'+INK+'"/>'+fan+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+'<path d="'+cleanBowl+'" fill="'+PAPER+'"/>'+fan+pin(BRASS,'#FFF3D8',2.2);
  add('Q2 · Open Folio ±30°, 5 pages','Wider opening, 5 narrower pages, single cover',{defs,body},{defs,body:dark});
}
// Q3: 24°, 3 petals, two-board cover + ribbon
{
  const id='q3';
  let defs=amberGrad(id);
  const {sector,cutPaths}=fanWedgePaths(24, [-8,8], 2.0);
  let fan='<path d="'+sector+'" fill="url(#g'+id+')"/>';
  for(const c of cutPaths) fan+='<path d="'+c+'" fill="'+INK+'"/>';
  let body='<path d="'+cleanBowl+'" fill="'+INK+'"/>'+fan+boards(INK,INK)+pin(BRASS,INK,2.1)+ribbon;
  let dark='<path d="'+cleanBowl+'" fill="'+PAPER+'"/>'+fan+boards(PAPER,PAPER)+pin(BRASS,'#FFF3D8',2.1)+ribbon;
  add('Q3 · Open Folio + open cover','Same 3-page opening, two cover boards with amber seam + bookmark',{defs,body},{defs,body:dark});
}
// Q4: 24°, 3 petals, paper pages + amber core
{
  const id='q4';
  let defs=amberGrad(id)+'<linearGradient id="pg'+id+'" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#FFE9BC"/><stop offset=".45" stop-color="#FFC05C"/><stop offset=".8" stop-color="#F6E4C0"/><stop offset="1" stop-color="'+PAPER+'"/></linearGradient>';
  const {sector,cutPaths}=fanWedgePaths(24, [-8,8], 2.0);
  let fan='<path d="'+sector+'" fill="url(#pg'+id+')"/>';
  for(const c of cutPaths) fan+='<path d="'+c+'" fill="'+INK+'"/>';
  let body=cover(INK)+'<path d="'+cleanBowl+'" fill="'+INK+'"/>'+fan+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+'<path d="'+cleanBowl+'" fill="'+PAPER+'"/>'+fan+pin(BRASS,'#FFF3D8',2.2);
  add('Q4 · Open Folio, paper pages','Pages read as cream paper lit from the gutter; ink cover',{defs,body},{defs,body:dark});
}
// Q5: 20°, 2 pages only (very slightly open), two boards + ribbon
{
  const id='q5';
  let defs=amberGrad(id);
  const {sector,cutPaths}=fanWedgePaths(19, [0], 1.8);
  let fan='<path d="'+sector+'" fill="url(#g'+id+')"/>';
  for(const c of cutPaths) fan+='<path d="'+c+'" fill="'+INK+'"/>';
  let body='<path d="'+cleanBowl+'" fill="'+INK+'"/>'+fan+boards(INK,INK)+pin(BRASS,INK,2.1)+ribbon;
  let dark='<path d="'+cleanBowl+'" fill="'+PAPER+'"/>'+fan+boards(PAPER,PAPER)+pin(BRASS,'#FFF3D8',2.1)+ribbon;
  add('Q5 · Open Folio, barely open (±19°, 2 pages)','Two pages just parted; two-board cover + bookmark',{defs,body},{defs,body:dark});
}

function svgOf(e,mode,size=0){const d=mode==='light'?e.light:e.dark; return '<svg xmlns="http://www.w3.org/2000/svg"'+(size?' width="'+size+'" height="'+size+'"':'')+' viewBox="0 0 64 64"><defs>'+d.defs+'</defs>'+d.body+'</svg>';}
function page(mode){
  let html='<!doctype html><meta charset="utf-8"><style>'+
    'body{margin:0;background:'+(mode==='light'?'#fbf7ef':'#0B111A')+';font:13px -apple-system,Inter,sans-serif;color:'+(mode==='light'?INK:PAPER)+';padding:24px}'+
    'h2{margin:0 0 14px;font-size:18px;font-weight:650}'+
    '.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:14px}'+
    '.card{background:'+(mode==='light'?'#fff':'#121B28')+';border:1px solid '+(mode==='light'?'#e4e2dc':'#2b3646')+';border-radius:14px;padding:12px 14px}'+
    '.name{font-weight:650;font-size:12.5px;margin-bottom:2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.desc{opacity:.6;font-size:10.5px;margin-bottom:8px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}'+
    '.row{display:flex;align-items:center;gap:14px}.big{flex:none}.sizes{display:flex;align-items:flex-end;gap:10px;flex-wrap:wrap}'+
    '.sizes > span{display:inline-flex;flex-direction:column;align-items:center;gap:3px}.sizes em{font-style:normal;font-size:8.5px;opacity:.45}'+
    '</style><h2>Open Folio — closed D, pages fanned open at the gutter ('+mode+')</h2><div class="grid">';
  for(const e of variants){
    const small=[64,48,32,24,16].map(px=>'<span>'+svgOf(e,mode,px)+'<em>'+px+'</em></span>').join('');
    html+='<div class="card"><div class="name">'+e.name+'</div><div class="desc">'+e.desc+'</div><div class="row"><div class="big">'+svgOf(e,mode,140)+'</div><div class="sizes">'+small+'</div></div></div>';
  }
  html+='</div>'; return html;
}
fs.writeFileSync(path.join(OUT,'proto8-light.html'),page('light'));
fs.writeFileSync(path.join(OUT,'proto8-dark.html'),page('dark'));
console.log('ok');
