import fs from 'node:fs';
import path from 'node:path';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const OUT = path.join(HERE, '..', 'build');

const INK='#0E1B2A', PAPER='#F4E7CE', AMBER='#FFB13B', VERM='#E2532A', BRASS='#E8A23C';
const D2R=Math.PI/180;

// ===== D bowl geometry =====
const H={x:21.5,y:32}, TOP=8, BOT=56, TIP=56, FLAT=34;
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
function petalBowl(span,bulge=.1){let d='M'+H.x+' '+TOP; d+='L'+P(deg(span[0]),rayHit(deg(span[0]))); for(let i=0;i<span.length-1;i++){const a=deg(span[i]),b=deg(span[i+1]),m=(a+b)/2; const ta=rayHit(a),tb=rayHit(b),tm=rayHit(m); const c=[H.x+Math.cos(m)*tm*(1+bulge),H.y+Math.sin(m)*tm*(1+bulge)]; d+='Q'+n(c[0])+' '+n(c[1])+' '+P(b,tb);} d+='L'+P(deg(span[span.length-1]),rayHit(deg(span[span.length-1]))); d+='L'+H.x+' '+BOT+'Z'; return d;}
function creaseWedge(thetaDeg,halfDeg,rim=0){const th=deg(thetaDeg),a=deg(halfDeg); const t1=rayHit(th-a)-rim,t2=rayHit(th+a)-rim,tm=rayHit(th)-rim*.25; return 'M'+H.x+' '+H.y+'L'+P(th-a,t1)+'Q'+P(th,tm*1.12)+' '+P(th+a,t2)+'Z';}
function amberGrad(id){return '<radialGradient id="g'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="36"><stop offset="0" stop-color="#FFF6E2"/><stop offset=".16" stop-color="#FFE1A4"/><stop offset=".48" stop-color="#FFBE58"/><stop offset=".8" stop-color="'+AMBER+'"/><stop offset="1" stop-color="#F0992C"/></radialGradient>';}
function paperGrad(id,cx=H.x,cy=H.y,r=34){return '<radialGradient id="p'+id+'" gradientUnits="userSpaceOnUse" cx="'+cx+'" cy="'+cy+'" r="'+r+'"><stop offset="0" stop-color="#FFF8EA"/><stop offset=".3" stop-color="#F9EDD6"/><stop offset="1" stop-color="'+PAPER+'"/></radialGradient>';}

const variants=[];

// ---------- Fanning Pages ----------
const leafPath = 'M12 8L34 8C47 8 56 17 56 32C56 47 47 56 34 56L12 56Z';
const leafBowl = petalBowl([-80,-52,-20,20,52,80], .085);
function fanning(id, front, back, opts={}){
  const rot = opts.rot || 7;
  const Hx=21.5, Hy=32;
  let defs=amberGrad(id)+paperGrad(id);
  const sheet=(angle,fill,stroke='',sw=0,extra='')=>'<g transform="rotate('+angle+' '+Hx+' '+Hy+')"><path d="'+leafPath+'" fill="'+fill+'"'+(stroke?' stroke="'+stroke+'" stroke-width="'+sw+'" stroke-linejoin="round"':'')+'/>'+extra+'</g>';
  let s='';
  // back sheets: +rot and -rot
  s+=sheet(rot, back, INK, 1.6);
  s+=sheet(-rot, back, INK, 1.6);
  // front sheet
  let frontExtra='';
  if(front==='paper'||front==='paper-amber'){
    // glow at hinge clipped to leaf? approximate with radial circle inside bowl after clipping
  }
  s+=sheet(0, front==='paper'?'url(#p'+id+')':front==='amber'?'url(#g'+id+')':front, INK, 2.2);
  return {defs,s};
}
{
  const id='l1';
  let {defs,s}=fanning(id,'paper','url(#g'+id+')',{rot:7});
  // creases + glow on front sheet
  let extra='';
  for(const a of [-80,-52,-20,20,52,80]) extra+='<path d="'+creaseWedge(a,1.4)+'" fill="'+INK+'"/>';
  // glow clipped to leaf
  defs+='<clipPath id="lc'+id+'"><path d="'+leafPath+'"/></clipPath><radialGradient id="hg'+id+'" gradientUnits="userSpaceOnUse" cx="21.5" cy="32" r="18"><stop offset="0" stop-color="#FFC15A" stop-opacity=".9"/><stop offset=".55" stop-color="#FFB13B" stop-opacity=".35"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
  let body='<g transform="rotate(7 21.5 32)"><path d="'+leafPath+'" fill="url(#g'+id+')"/></g><g transform="rotate(-7 21.5 32)"><path d="'+leafPath+'" fill="url(#g'+id+')"/></g>';
  body+='<path d="'+leafPath+'" fill="url(#p'+id+')"/>';
  body+='<circle cx="21.5" cy="32" r="20" fill="url(#hg'+id+')" clip-path="url(#lc'+id+')"/>';
  body+=extra;
  body+='<path d="'+leafPath+'" fill="none" stroke="'+INK+'" stroke-width="2.2" stroke-linejoin="round"/>';
  // spine on top
  body='<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+INK+'"/>'+body;
  body+='<circle cx="21.5" cy="32" r="3.2" fill="'+INK+'"/><circle cx="21.5" cy="32" r="2.3" fill="'+BRASS+'"/>';
  let darkBody=body.replace('<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+INK+'"/>','<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+PAPER+'"/>');
  variants.push({name:'L1 · Fanning Pages (paper front)',desc:'Slightly fanned D-shaped page sheets: cream top leaf, amber under-leaves, ink cover',light:{defs,body},dark:{defs,body:darkBody}});
}
{
  const id='l2';
  let defs=amberGrad(id)+paperGrad(id);
  let body='<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+INK+'"/>';
  // back leaves: paper + ink
  body+='<g transform="rotate(7 21.5 32)"><path d="'+leafPath+'" fill="url(#p'+id+')" stroke="'+INK+'" stroke-width="2"/></g>';
  body+='<g transform="rotate(-7 21.5 32)"><path d="'+leafPath+'" fill="url(#p'+id+')" stroke="'+INK+'" stroke-width="2"/></g>';
  body+='<path d="'+leafPath+'" fill="url(#g'+id+')"/>';
  for(const a of [-80,-52,-20,20,52,80]) body+='<path d="'+creaseWedge(a,1.4)+'" fill="'+INK+'"/>';
  body+='<path d="'+leafPath+'" fill="none" stroke="'+INK+'" stroke-width="2.2" stroke-linejoin="round"/>';
  body+='<circle cx="21.5" cy="32" r="3.2" fill="'+INK+'"/><circle cx="21.5" cy="32" r="2.3" fill="'+BRASS+'"/>';
  let darkBody='<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+PAPER+'"/>'+body.replace('<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+INK+'"/>','');
  variants.push({name:'L2 · Fanning Pages (amber front)',desc:'Amber-lit top leaf over cream under-leaves; ink cover + brass pin',light:{defs,body},dark:{defs,body:darkBody}});
}

// ---------- Counter Lamp ----------
const counter='M23 17L32 17C42 17 47 23 47 32C47 41 42 47 32 47L23 47Z';
const outerBowl='M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21.5 56L21.5 8Z';
{
  const id='c1';
  let defs=amberGrad(id)+paperGrad(id)+'<clipPath id="cc'+id+'"><path d="'+counter+'"/></clipPath>';
  // D ring: stem + bowl with counter hole via evenodd path
  const ring='M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21.5 56L21.5 8Z M32 17C42 17 47 23 47 32C47 41 42 47 32 47L23 47L23 17Z';
  let body='<path d="'+ring+'" fill="'+INK+'" fill-rule="evenodd"/>';
  body+='<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+INK+'"/>';
  // mini fan inside counter
  body+='<g clip-path="url(#cc'+id+')">';
  body+='<rect x="20" y="15" width="30" height="34" fill="url(#g'+id+')"/>';
  // page creases inside counter radiating from hinge point (23,32)
  const hx=23, hy=32;
  for(const a of [-52,-20,20,52]){
    const th=deg(a); const ex=hx+Math.cos(th)*28, ey=hy+Math.sin(th)*28;
    body+='<line x1="'+hx+'" y1="'+hy+'" x2="'+n(ex)+'" y2="'+n(ey)+'" stroke="'+INK+'" stroke-width="2.2" stroke-linecap="round"/>';
  }
  body+='<circle cx="'+hx+'" cy="'+hy+'" r="3" fill="#FFF1D2"/></g>';
  let darkBody=body.replace(/<path d="M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21.5 56L21.5 8Z M32 17C42 17 47 23 47 32C47 41 42 47 32 47L23 47L23 17Z" fill="#0E1B2A"/,'<path d="M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21.5 56L21.5 8Z M32 17C42 17 47 23 47 32C47 41 42 47 32 47L23 47L23 17Z" fill="'+PAPER+'"/');
  // simpler: rebuild dark explicitly
  let dark='<path d="'+ring+'" fill="'+PAPER+'" fill-rule="evenodd"/><rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+PAPER+'"/>'+body.substring(body.indexOf('<g clip-path'));
  variants.push({name:'C1 · Counter Lamp (lit window)',desc:'Thick ink D frame; fanned pages glow inside the counter',light:{defs,body},dark:{defs,body:dark}});
}
{
  const id='c2';
  let defs=paperGrad(id)+'<clipPath id="cc'+id+'"><path d="'+counter+'"/></clipPath><radialGradient id="hg'+id+'" gradientUnits="userSpaceOnUse" cx="23" cy="32" r="18"><stop offset="0" stop-color="#FFC15A" stop-opacity=".9"/><stop offset=".6" stop-color="#FFB13B" stop-opacity=".3"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
  const ring='M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21.5 56L21.5 8Z M32 17C42 17 47 23 47 32C47 41 42 47 32 47L23 47L23 17Z';
  let body='<g clip-path="url(#cc'+id+')"><rect x="20" y="15" width="30" height="34" fill="url(#p'+id+')"/><circle cx="23" cy="32" r="18" fill="url(#hg'+id+')"/></g>';
  body+='<path d="'+ring+'" fill="'+INK+'" fill-rule="evenodd"/><rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+INK+'"/>';
  // ink page lines inside counter
  body+='<g clip-path="url(#cc'+id+')">';
  const hx=23, hy=32;
  for(const a of [-40,0,40]){const th=deg(a); body+='<line x1="'+hx+'" y1="'+hy+'" x2="'+n(hx+Math.cos(th)*28)+'" y2="'+n(hy+Math.sin(th)*28)+'" stroke="'+INK+'" stroke-width="2" stroke-linecap="round"/>';}
  body+='</g><circle cx="23" cy="32" r="3" fill="'+INK+'"/><circle cx="23" cy="32" r="2" fill="'+BRASS+'"/>';
  let dark=body.replace(/fill="#0E1B2A" fill-rule="evenodd"/g,'fill="'+PAPER+'" fill-rule="evenodd"').replace('<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="#0E1B2A"/>','<rect x="8" y="7" width="13.5" height="50" rx="3.4" fill="'+PAPER+'"/>');
  variants.push({name:'C2 · Counter Lamp (paper book)',desc:'Ink D frame; cream page fan + amber light inside the counter',light:{defs,body},dark:{defs,body:dark}});
}

// ---------- Open Cover object ----------
{
  const id='o1';
  let defs=amberGrad(id);
  const bowl=petalBowl([-80,-52,-20,20,52,80], .085);
  let cover='<rect x="7" y="6.5" width="10.2" height="51" rx="3.2" fill="'+INK+'"/>';
  cover+='<rect x="17.9" y="9.5" width="3.9" height="45" rx="1.9" fill="'+INK+'"/>';
  cover+='<rect x="17.2" y="11" width="0.75" height="42" rx=".37" fill="'+AMBER+'"/>';
  let fan='<path d="'+bowl+'" fill="url(#g'+id+')"/>';
  for(const a of [-80,-52,-20,20,52,80]) fan+='<path d="'+creaseWedge(a,1.5)+'" fill="'+INK+'"/>';
  let body=fan+cover+'<circle cx="21.5" cy="32" r="3" fill="'+INK+'"/><circle cx="21.5" cy="32" r="2.1" fill="'+BRASS+'"/>';
  // ribbon
  body+='<path d="M10 57L13 57L13 63.5L11.5 62.2L10 63.5Z" fill="'+VERM+'"/>';
  // dark: covers paper, fan same
  let dark=fan+'<rect x="7" y="6.5" width="10.2" height="51" rx="3.2" fill="'+PAPER+'"/><rect x="17.9" y="9.5" width="3.9" height="45" rx="1.9" fill="'+PAPER+'"/><rect x="17.2" y="11" width="0.75" height="42" rx=".37" fill="'+AMBER+'"/>'+'<circle cx="21.5" cy="32" r="3" fill="'+INK+'"/><circle cx="21.5" cy="32" r="2.1" fill="'+BRASS+'"/><path d="M10 57L13 57L13 63.5L11.5 62.2L10 63.5Z" fill="'+VERM+'"/>';
  variants.push({name:'O1 · Open Cover + ribbon',desc:'Two cover boards with amber seam, lit petal fan, brass pin, vermilion bookmark',light:{defs,body},dark:{defs,body:dark}});
}
{
  const id='o2';
  let defs=paperGrad(id);
  const bowl=petalBowl([-80,-52,-20,20,52,80], .085);
  let cover='<rect x="7" y="6.5" width="10.2" height="51" rx="3.2" fill="'+INK+'"/><rect x="17.9" y="9.5" width="3.9" height="45" rx="1.9" fill="'+INK+'"/><rect x="17.2" y="11" width="0.75" height="42" rx=".37" fill="'+VERM+'"/>';
  let fan='<path d="'+bowl+'" fill="url(#p'+id+')"/>';
  for(const a of [-80,-52,-20,20,52,80]) fan+='<path d="'+creaseWedge(a,1.5)+'" fill="'+INK+'"/>';
  fan+='<path d="'+bowl+'" fill="none" stroke="'+INK+'" stroke-width="2.2" stroke-linejoin="round"/>';
  let body=fan+cover+'<circle cx="21.5" cy="32" r="3" fill="'+INK+'"/><circle cx="21.5" cy="32" r="2.1" fill="'+BRASS+'"/>';
  body+='<path d="M10 57L13 57L13 63.5L11.5 62.2L10 63.5Z" fill="'+VERM+'"/>';
  let dark=fan+'<rect x="7" y="6.5" width="10.2" height="51" rx="3.2" fill="'+PAPER+'"/><rect x="17.9" y="9.5" width="3.9" height="45" rx="1.9" fill="'+PAPER+'"/><rect x="17.2" y="11" width="0.75" height="42" rx=".37" fill="'+VERM+'"/>'+'<circle cx="21.5" cy="32" r="3" fill="'+INK+'"/><circle cx="21.5" cy="32" r="2.1" fill="'+BRASS+'"/><path d="M10 57L13 57L13 63.5L11.5 62.2L10 63.5Z" fill="'+VERM+'"/>';
  variants.push({name:'O2 · Open Cover, paper fan',desc:'Same two-board cover, cream fan with ink creases, vermilion accents',light:{defs,body},dark:{defs,body:dark}});
}

function svgOf(e,mode,size=0){const d=mode==='light'?e.light:e.dark; return '<svg xmlns="http://www.w3.org/2000/svg"'+(size?' width="'+size+'" height="'+size+'"':'')+' viewBox="0 0 64 64"><defs>'+d.defs+'</defs>'+d.body+'</svg>';}
function page(mode){
  let html='<!doctype html><meta charset="utf-8"><style>'+
    'body{margin:0;background:'+(mode==='light'?'#fbf7ef':'#0B111A')+';font:13px -apple-system,Inter,sans-serif;color:'+(mode==='light'?INK:PAPER)+';padding:24px}'+
    'h2{margin:0 0 16px;font-size:18px;font-weight:650;letter-spacing:-.02em}'+
    '.grid{display:grid;grid-template-columns:repeat(2,1fr);gap:16px}'+
    '.card{background:'+(mode==='light'?'#fff':'#121B28')+';border:1px solid '+(mode==='light'?'#e4e2dc':'#2b3646')+';border-radius:14px;padding:14px 16px 16px}'+
    '.name{font-weight:650;font-size:13.5px;margin-bottom:2px}.desc{opacity:.65;font-size:11.5px;margin-bottom:10px;height:15px;overflow:hidden;white-space:nowrap;text-overflow:ellipsis}'+
    '.row{display:flex;align-items:center;gap:22px}.big{flex:none}.sizes{display:flex;align-items:flex-end;gap:12px}'+
    '.sizes > span{display:inline-flex;flex-direction:column;align-items:center;gap:4px}.sizes em{font-style:normal;font-size:9px;opacity:.45}'+
    '</style><h2>Structural alternatives — fanning pages / counter lamp / open cover ('+mode+')</h2><div class="grid">';
  for(const e of variants){
    const small=[64,48,32,24,16].map(px=>'<span>'+svgOf(e,mode,px)+'<em>'+px+'</em></span>').join('');
    html+='<div class="card"><div class="name">'+e.name+'</div><div class="desc">'+e.desc+'</div><div class="row"><div class="big">'+svgOf(e,mode,170)+'</div><div class="sizes">'+small+'</div></div></div>';
  }
  html+='</div>'; return html;
}
fs.writeFileSync(path.join(OUT,'proto4-light.html'),page('light'));
fs.writeFileSync(path.join(OUT,'proto4-dark.html'),page('dark'));
console.log('ok');
