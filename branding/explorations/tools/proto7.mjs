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
function petalBowl(creases, notchFn, bulgeFn){const valley=a=>{const th=deg(a); const r=rayHit(th)-notchFn(a); return [H.x+Math.cos(th)*r,H.y+Math.sin(th)*r];}; let d='M'+H.x+' '+TOP; const v0=valley(creases[0]); d+='L'+n(v0[0])+' '+n(v0[1]); for(let i=0;i<creases.length-1;i++){const a=deg(creases[i]),b=deg(creases[i+1]),m=(a+b)/2; const tm=rayHit(m)*(1+bulgeFn(m/D2R)); const c=[H.x+Math.cos(m)*tm,H.y+Math.sin(m)*tm]; const vb=valley(creases[i+1]); d+='Q'+n(c[0])+' '+n(c[1])+' '+n(vb[0])+' '+n(vb[1]);} const vl=valley(creases[creases.length-1]); d+='L'+n(vl[0])+' '+n(vl[1])+'L'+H.x+' '+BOT+'Z'; return d;}
function creaseWedge(thetaDeg,halfDeg,rim=0){const th=deg(thetaDeg),a=deg(halfDeg); const t1=rayHit(th-a)-rim,t2=rayHit(th+a)-rim,tm=rayHit(th)-rim*.25; return 'M'+H.x+' '+H.y+'L'+P(th-a,t1)+'Q'+P(th,tm*1.12)+' '+P(th+a,t2)+'Z';}
function amberGrad(id){return '<radialGradient id="g'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="36"><stop offset="0" stop-color="#FFF6E2"/><stop offset=".16" stop-color="#FFE1A4"/><stop offset=".48" stop-color="#FFBE58"/><stop offset=".8" stop-color="'+AMBER+'"/><stop offset="1" stop-color="#F0992C"/></radialGradient>';}
function paperGrad(id){return '<radialGradient id="p'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="34"><stop offset="0" stop-color="#FFF8EA"/><stop offset=".3" stop-color="#F9EDD6"/><stop offset="1" stop-color="'+PAPER+'"/></radialGradient>';}
function litGrad(id){return '<radialGradient id="lp'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="34"><stop offset="0" stop-color="#FFD98A"/><stop offset=".30" stop-color="#FFC56A"/><stop offset=".52" stop-color="#F8E6C0"/><stop offset=".8" stop-color="'+PAPER+'"/><stop offset="1" stop-color="#EFDDBD"/></radialGradient>';}
const seamGrad=(id)=>'<linearGradient id="s'+id+'" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFD27A"/><stop offset=".5" stop-color="'+AMBER+'"/><stop offset="1" stop-color="#E88925"/></linearGradient>';

const CREASES=[-80,-52,-20,20,52,80];
const NOTCH=a=>Math.abs(Math.abs(a)-80)<1?0:2.4;
const BULGE=a=>Math.abs(Math.abs(a)-80)<1?0.055:0.13;
const bowl=petalBowl(CREASES, NOTCH, BULGE);
const cover=(fill=INK)=>'<rect x="8" y="6.8" width="13.5" height="50.4" rx="3.5" fill="'+fill+'"/>';
const pin=(fill,ring,r=2.4)=>'<circle cx="'+H.x+'" cy="'+H.y+'" r="'+(r+0.9)+'" fill="'+ring+'"/><circle cx="'+H.x+'" cy="'+H.y+'" r="'+r+'" fill="'+fill+'"/>';

const variants=[];

// ===== Fanning pages (layered D leaves) =====
const leaf='M16 8L34 8C47 8 56 17 56 32C56 47 47 56 34 56L16 56Z';
{
  const id='f1';
  let defs=amberGrad(id)+paperGrad(id)+'<clipPath id="lc'+id+'"><path d="'+leaf+'"/></clipPath><radialGradient id="hg'+id+'" gradientUnits="userSpaceOnUse" cx="21.5" cy="32" r="20"><stop offset="0" stop-color="#FFC15A" stop-opacity=".9"/><stop offset=".55" stop-color="#FFB13B" stop-opacity=".35"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
  let back='<g transform="rotate(10 21.5 32)"><path d="'+leaf+'" fill="url(#g'+id+')" stroke="'+INK+'" stroke-width="1.8"/></g><g transform="rotate(-10 21.5 32)"><path d="'+leaf+'" fill="url(#g'+id+')" stroke="'+INK+'" stroke-width="1.8"/></g>';
  let front='<path d="'+leaf+'" fill="url(#p'+id+')"/><circle cx="21.5" cy="32" r="22" fill="url(#hg'+id+')" clip-path="url(#lc'+id+')"/>';
  for(const a of [-52,-20,20,52]) front+='<path d="'+creaseWedge(a,1.8)+'" fill="'+INK+'"/>';
  front+='<path d="'+leaf+'" fill="none" stroke="'+INK+'" stroke-width="2.3" stroke-linejoin="round"/>';
  let body=cover(INK)+back+front+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+back+front+pin('#FFF3D8',INK,2.2);
  variants.push({name:'F1 · Fanning Pages (2 under-leaves)',desc:'Cream D leaf fanned slightly over two amber leaves; ink cover, pin, creases',light:{defs,body},dark:{defs,body}});
}
{
  const id='f2';
  let defs=amberGrad(id)+paperGrad(id);
  const leaf2='M16 8L34 8C47 8 56 17 56 32C56 47 47 56 34 56L16 56Z';
  let back='';
  // two amber + two cream layers
  back+='<g transform="rotate(16 21.5 32)"><path d="'+leaf2+'" fill="url(#g'+id+')" stroke="'+INK+'" stroke-width="1.5"/></g>';
  back+='<g transform="rotate(-16 21.5 32)"><path d="'+leaf2+'" fill="url(#g'+id+')" stroke="'+INK+'" stroke-width="1.5"/></g>';
  back+='<g transform="rotate(8 21.5 32)"><path d="'+leaf2+'" fill="url(#p'+id+')" stroke="'+INK+'" stroke-width="1.7"/></g>';
  back+='<g transform="rotate(-8 21.5 32)"><path d="'+leaf2+'" fill="url(#p'+id+')" stroke="'+INK+'" stroke-width="1.7"/></g>';
  let front='<path d="'+leaf2+'" fill="url(#g'+id+')"/>';
  for(const a of [-52,-20,20,52]) front+='<path d="'+creaseWedge(a,1.8)+'" fill="'+INK+'"/>';
  front+='<path d="'+leaf2+'" fill="none" stroke="'+INK+'" stroke-width="2.3" stroke-linejoin="round"/>';
  let body=cover(INK)+back+front+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+back+front+pin('#FFF3D8',INK,2.2);
  variants.push({name:'F2 · Fanning Pages (amber front, 4 under-leaves)',desc:'Amber top leaf, cream+amber under-leaves fanned ±8°/±16°',light:{defs,body},dark:{defs,body}});
}

// ===== Open Cover refinement =====
function boards(backFill, frontFill, seamId){
  return '<rect x="7" y="6.5" width="10.2" height="51" rx="3.2" fill="'+backFill+'"/>'+
    '<rect x="17.95" y="9.5" width="3.9" height="45" rx="1.9" fill="'+frontFill+'"/>'+
    '<rect x="17.2" y="11" width="0.75" height="42" rx=".37" fill="url(#s'+seamId+')"/>';
}
const ribbon='<path d="M10 57L13 57L13 63.5L11.5 62.2L10 63.5Z" fill="'+VERM+'"/>';
{
  const id='o3';
  let defs=amberGrad(id)+seamGrad(id);
  let fan='<path d="'+bowl+'" fill="url(#g'+id+')"/>';
  for(const a of CREASES) fan+='<path d="'+creaseWedge(a,1.7)+'" fill="'+INK+'"/>';
  let body=fan+boards(INK,INK,id)+pin(BRASS,INK,2.1)+ribbon;
  let dark=fan+boards(PAPER,PAPER,id)+pin(BRASS,'#FFF3D8',2.1)+ribbon;
  variants.push({name:'O3 · Open Cover (amber fan, ribbon)',desc:'Two cover boards, amber gutter seam, deep scalloped amber fan, bookmark',light:{defs,body},dark:{defs,body:dark}});
}
{
  const id='o4';
  let defs=paperGrad(id)+seamGrad(id)+'<clipPath id="c'+id+'"><path d="'+bowl+'"/></clipPath><radialGradient id="h'+id+'" gradientUnits="userSpaceOnUse" cx="21.5" cy="32" r="22"><stop offset="0" stop-color="#FFC15A" stop-opacity=".95"/><stop offset=".5" stop-color="#FFB13B" stop-opacity=".45"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
  let fan='<path d="'+bowl+'" fill="url(#p'+id+')"/><circle cx="21.5" cy="32" r="24" fill="url(#h'+id+')" clip-path="url(#c'+id+')"/>';
  for(const a of CREASES) fan+='<path d="'+creaseWedge(a,1.7)+'" fill="'+INK+'"/>';
  fan+='<path d="'+bowl+'" fill="none" stroke="'+INK+'" stroke-width="2.3" stroke-linejoin="round"/>';
  let body=fan+boards(INK,INK,id)+pin(BRASS,INK,2.1)+ribbon;
  let dark=fan+boards(PAPER,PAPER,id)+pin(BRASS,'#FFF3D8',2.1)+ribbon;
  variants.push({name:'O4 · Open Cover (paper fan, ribbon)',desc:'Two cover boards, amber gutter seam, paper fan with ink contour + glow, bookmark',light:{defs,body},dark:{defs,body:dark}});
}

// ===== Counter Lamp refinement =====
const counter='M23 17L32 17C42 17 47 23 47 32C47 41 42 47 32 47L23 47Z';
const ring='M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21.5 56L21.5 8Z M32 17C42 17 47 23 47 32C47 41 42 47 32 47L23 47L23 17Z';
{
  const id='c3';
  let defs=amberGrad(id)+'<clipPath id="cc'+id+'"><path d="'+counter+'"/></clipPath><radialGradient id="pg'+id+'" gradientUnits="userSpaceOnUse" cx="23" cy="32" r="23"><stop offset="0" stop-color="#FFE3A8"/><stop offset=".35" stop-color="#FFC05C"/><stop offset=".75" stop-color="#FFB13B"/><stop offset="1" stop-color="#EE8F28"/></radialGradient>';
  let inner='<g clip-path="url(#cc'+id+')"><rect x="20" y="15" width="30" height="34" fill="url(#pg'+id+')"/>';
  // 3 ink page cut wedges from hinge, leaving amber petals
  const hx=23, hy=32;
  for(const a of [-38,0,38]){const th=deg(a); inner+='<path d="M'+hx+' '+hy+'L'+n(hx+Math.cos(th-0.03)*26)+' '+n(hy+Math.sin(th-0.03)*26)+'L'+n(hx+Math.cos(th+0.03)*26)+' '+n(hy+Math.sin(th+0.03)*26)+'Z" fill="'+INK+'"/>';}
  inner+='<circle cx="'+hx+'" cy="'+hy+'" r="3.2" fill="'+INK+'"/><circle cx="'+hx+'" cy="'+hy+'" r="2.2" fill="'+BRASS+'"/></g>';
  let body='<path d="'+ring+'" fill="'+INK+'" fill-rule="evenodd"/>'+cover(INK)+inner;
  let dark='<path d="'+ring+'" fill="'+PAPER+'" fill-rule="evenodd"/>'+cover(PAPER)+inner;
  // the ink lines inside disappear on dark? inner uses ink wedge lines over amber fill, fine
  variants.push({name:'C3 · Counter Lamp (reambered petals)',desc:'Thick ink D frame; amber page fan glows inside the counter',light:{defs,body},dark:{defs,body:dark}});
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
    '</style><h2>Structural refinement — fanning leaves / open cover / counter lamp ('+mode+')</h2><div class="grid">';
  for(const e of variants){
    const small=[64,48,32,24,16].map(px=>'<span>'+svgOf(e,mode,px)+'<em>'+px+'</em></span>').join('');
    html+='<div class="card"><div class="name">'+e.name+'</div><div class="desc">'+e.desc+'</div><div class="row"><div class="big">'+svgOf(e,mode,140)+'</div><div class="sizes">'+small+'</div></div></div>';
  }
  html+='</div>'; return html;
}
fs.writeFileSync(path.join(OUT,'proto7-light.html'),page('light'));
fs.writeFileSync(path.join(OUT,'proto7-dark.html'),page('dark'));
console.log('ok');
