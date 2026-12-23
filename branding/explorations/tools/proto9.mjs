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
const cover=(fill=INK)=>'<rect x="8" y="6.8" width="13.5" height="50.4" rx="3.5" fill="'+fill+'"/>';
const pin=(fill,ring,r=2.4)=>'<circle cx="'+H.x+'" cy="'+H.y+'" r="'+(r+0.9)+'" fill="'+ring+'"/><circle cx="'+H.x+'" cy="'+H.y+'" r="'+r+'" fill="'+fill+'"/>';

const CREASES=[-80,-52,-20,20,52,80];
const NOTCH=a=>Math.abs(Math.abs(a)-80)<1?0:2.4;
const BULGE=a=>Math.abs(Math.abs(a)-80)<1?0.055:0.13;
const bowl=petalBowl(CREASES, NOTCH, BULGE);
const variants=[];

// Fanning pages, clean under-leaves
function fanning(name, desc, rotations, underFills, frontStyle, opts={}){
  const id='f'+variants.length;
  const leaf='M16 8L34 8C47 8 56 17 56 32C56 47 47 56 34 56L16 56Z';
  let defs=amberGrad(id)+paperGrad(id);
  let under='';
  rotations.forEach((r,i)=>{ under+='<g transform="rotate('+r+' 21.5 32)"><path d="'+leaf+'" fill="'+(underFills[i].startsWith('url')?underFills[i]:underFills[i])+'"/></g>'; });
  let front='';
  if(frontStyle==='paper'){
    defs+='<clipPath id="lc'+id+'"><path d="'+leaf+'"/></clipPath><radialGradient id="hg'+id+'" gradientUnits="userSpaceOnUse" cx="21.5" cy="32" r="20"><stop offset="0" stop-color="#FFC15A" stop-opacity=".9"/><stop offset=".55" stop-color="#FFB13B" stop-opacity=".35"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
    front='<path d="'+leaf+'" fill="url(#p'+id+')"/><circle cx="21.5" cy="32" r="22" fill="url(#hg'+id+')" clip-path="url(#lc'+id+')"/>';
    for(const a of [-52,-20,20,52]) front+='<path d="'+creaseWedge(a,1.8)+'" fill="'+INK+'"/>';
    front+='<path d="'+leaf+'" fill="none" stroke="'+INK+'" stroke-width="2.3" stroke-linejoin="round"/>';
  } else {
    front='<path d="'+leaf+'" fill="url(#g'+id+')"/>';
    for(const a of [-52,-20,20,52]) front+='<path d="'+creaseWedge(a,1.8)+'" fill="'+INK+'"/>';
    front+='<path d="'+leaf+'" fill="none" stroke="'+INK+'" stroke-width="2.3" stroke-linejoin="round"/>';
  }
  let body=cover(INK)+under+front+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+under+front+pin('#FFF3D8',INK,2.2);
  variants.push({name,desc,light:{defs,body},dark:{defs,body:dark}});
}
fanning('F3 · Fanning Pages (2 under-leaves, no strokes)','Cream top leaf, two amber under-leaves rotated ±9°; ink cover and pin',[9,-9],['url(#ga)','url(#ga)'],'paper');
fanning('F4 · Fanning Pages (4 under-leaves, no strokes)','Cream top leaf, amber under-leaves at ±9° and ±17°',[17,-17,9,-9],['url(#ga)','url(#ga)','url(#ga)','url(#ga)'],'paper');
fanning('F5 · Fanning Pages (amber top, 2 under)','Amber top leaf with ink outline; amber under-leaves ±9°',[9,-9],['url(#ga)','url(#ga)'],'amber');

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
    '</style><h2>Fanning pages — clean layered under-leaves ('+mode+')</h2><div class="grid">';
  for(const e of variants){
    const small=[64,48,32,24,16].map(px=>'<span>'+svgOf(e,mode,px)+'<em>'+px+'</em></span>').join('');
    html+='<div class="card"><div class="name">'+e.name+'</div><div class="desc">'+e.desc+'</div><div class="row"><div class="big">'+svgOf(e,mode,140)+'</div><div class="sizes">'+small+'</div></div></div>';
  }
  html+='</div>'; return html;
}
fs.writeFileSync(path.join(OUT,'proto9-light.html'),page('light'));
fs.writeFileSync(path.join(OUT,'proto9-dark.html'),page('dark'));
console.log('ok');
