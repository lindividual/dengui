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

function petalBowl(creases, notchFn, bulgeFn){
  const valley=(a)=>{const th=deg(a); const r=rayHit(th)-notchFn(a); return [H.x+Math.cos(th)*r, H.y+Math.sin(th)*r];};
  let d='M'+H.x+' '+TOP;
  const v0=valley(creases[0]);
  d+='L'+n(v0[0])+' '+n(v0[1]);
  for(let i=0;i<creases.length-1;i++){
    const a=deg(creases[i]), b=deg(creases[i+1]), m=(a+b)/2;
    const tm=rayHit(m)*(1+bulgeFn(m/D2R));
    const c=[H.x+Math.cos(m)*tm, H.y+Math.sin(m)*tm];
    const vb=valley(creases[i+1]);
    d+='Q'+n(c[0])+' '+n(c[1])+' '+n(vb[0])+' '+n(vb[1]);
  }
  const vlast=valley(creases[creases.length-1]);
  d+='L'+n(vlast[0])+' '+n(vlast[1])+'L'+H.x+' '+BOT+'Z';
  return d;
}
function creaseWedge(thetaDeg,halfDeg,rim=0){const th=deg(thetaDeg),a=deg(halfDeg); const t1=rayHit(th-a)-rim,t2=rayHit(th+a)-rim,tm=rayHit(th)-rim*.25; return 'M'+H.x+' '+H.y+'L'+P(th-a,t1)+'Q'+P(th,tm*1.12)+' '+P(th+a,t2)+'Z';}
function amberGrad(id){return '<radialGradient id="g'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="36"><stop offset="0" stop-color="#FFF6E2"/><stop offset=".16" stop-color="#FFE1A4"/><stop offset=".48" stop-color="#FFBE58"/><stop offset=".8" stop-color="'+AMBER+'"/><stop offset="1" stop-color="#F0992C"/></radialGradient>';}
function paperGrad(id){return '<radialGradient id="p'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="34"><stop offset="0" stop-color="#FFF8EA"/><stop offset=".3" stop-color="#F9EDD6"/><stop offset="1" stop-color="'+PAPER+'"/></radialGradient>';}
function litGrad(id){return '<radialGradient id="lp'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="34"><stop offset="0" stop-color="#FFD98A"/><stop offset=".30" stop-color="#FFC56A"/><stop offset=".52" stop-color="#F8E6C0"/><stop offset=".8" stop-color="'+PAPER+'"/><stop offset="1" stop-color="#EFDDBD"/></radialGradient>';}
const cover=(fill=INK)=>'<rect x="8" y="6.8" width="13.5" height="50.4" rx="3.5" fill="'+fill+'"/>';
const pin=(fill,ring,r=2.4)=>'<circle cx="'+H.x+'" cy="'+H.y+'" r="'+(r+0.9)+'" fill="'+ring+'"/><circle cx="'+H.x+'" cy="'+H.y+'" r="'+r+'" fill="'+fill+'"/>';

const variants=[];
function build(id, creases, notchMap, bulgeMap, style, opts={}){
  // notchMap/bulgeMap: arrays per interval? use functions generated
  const notchFn=a=>notchMap(a); const bulgeFn=a=>bulgeMap(a);
  const bowl=petalBowl(creases, notchFn, bulgeFn);
  let defs='', body='';
  if(style==='amber'||style==='gutter') defs+=amberGrad(id);
  if(style==='paper'||style==='lit') defs+=paperGrad(id)+'<clipPath id="c'+id+'"><path d="'+bowl+'"/></clipPath><radialGradient id="h'+id+'" gradientUnits="userSpaceOnUse" cx="21.5" cy="32" r="22"><stop offset="0" stop-color="#FFC15A" stop-opacity=".95"/><stop offset=".5" stop-color="#FFB13B" stop-opacity=".45"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
  if(style==='lit') defs+=litGrad(id);
  const cw=opts.creaseHalf||1.8;
  if(style==='amber'){
    body+='<path d="'+bowl+'" fill="url(#g'+id+')"/>';
    for(const a of creases) body+='<path d="'+creaseWedge(a,cw)+'" fill="'+INK+'"/>';
    body+=pin('#FFF3D8',INK,2.4);
  } else if(style==='gutter'){
    body+='<path d="'+bowl+'" fill="'+INK+'"/>';
    for(const a of opts.cuts||[-52,-20,20,52]) body+='<path d="'+creaseWedge(a,opts.cutHalf||2.2)+'" fill="url(#g'+id+')"/>';
    body+='<circle cx="21.5" cy="32" r="3.6" fill="url(#g'+id+')"/>'+pin(BRASS,INK,2.0);
  } else {
    body+='<path d="'+bowl+'" fill="url(#'+(style==='lit'?'lp':'p')+id+')"/>';
    body+='<circle cx="21.5" cy="32" r="24" fill="url(#h'+id+')" clip-path="url(#c'+id+')"/>';
    for(const a of creases) body+='<path d="'+creaseWedge(a,cw)+'" fill="'+INK+'"/>';
    body+='<path d="'+bowl+'" fill="none" stroke="'+INK+'" stroke-width="2.3" stroke-linejoin="round"/>';
    body+=pin('#FFF3D8',INK,2.2);
  }
  return {defs, bowl, lightBody:cover(INK)+body, darkBody:cover(PAPER)+body};
}

// topology A: 6 creases, outer shoulders exact, valleys at inner creases
{
  const id='a';
  const creases=[-80,-52,-20,20,52,80];
  const notch=a=>Math.abs(Math.abs(a)-80)<1?0:2.0;
  const bulge=a=>Math.abs(Math.abs(a)-80)<1?0.055:0.12;
  for(const st of ['paper','lit','amber']){
    const b=build(id+st, creases, notch, bulge, st);
    variants.push({name:'T'+variants.length+' · '+st+' (6 creases, clean shoulder)',desc:'Outer shoulders on boundary; inner valleys 2.0; outer bulge .055',light:{defs:b.defs,body:b.lightBody},dark:{defs:b.defs,body:b.darkBody}});
  }
  const g=build('g'+id, creases, notch, bulge, 'gutter');
  variants.push({name:'T'+variants.length+' · gutter (6 creases, clean shoulder)',desc:'Ink petals, amber slits at 4 inner creases',light:{defs:g.defs,body:g.lightBody},dark:{defs:g.defs,body:g.darkBody}});
}
// topology B: 4 creases only (no shoulder creases)
{
  const id='b';
  const creases=[-52,-20,20,52];
  const notch=a=>2.0;
  const bulge=a=>Math.abs(Math.abs(a)-36)<1?0.1:0.13;
  for(const st of ['paper','amber']){
    const b=build(id+st, creases, notch, bulge, st);
    variants.push({name:'T'+variants.length+' · '+st+' (4 creases)',desc:'Flat shoulders, 3 petal bodies, 4 crease lines',light:{defs:b.defs,body:b.lightBody},dark:{defs:b.defs,body:b.darkBody}});
  }
  const g=build('g'+id, creases, notch, bulge, 'gutter');
  variants.push({name:'T'+variants.length+' · gutter (4 creases)',desc:'Ink petals; only 3 petals + flat shoulders',light:{defs:g.defs,body:g.lightBody},dark:{defs:g.defs,body:g.darkBody}});
}
// topology C: 6 creases, deeper scallop
{
  const id='c';
  const creases=[-80,-50,-18,18,50,80];
  const notch=a=>Math.abs(Math.abs(a)-80)<1?0:3.2;
  const bulge=a=>Math.abs(Math.abs(a)-80)<1?0.03:0.16;
  const b=build(id, creases, notch, bulge, 'amber');
  variants.push({name:'T'+variants.length+' · amber (deep scallop)',desc:'Deeper valleys 3.2 and petals bulge more',light:{defs:b.defs,body:b.lightBody},dark:{defs:b.defs,body:b.darkBody}});
  const p=build('p'+id, creases, notch, bulge, 'paper');
  variants.push({name:'T'+variants.length+' · paper (deep scallop)',desc:'Deep scalloped paper fan',light:{defs:p.defs,body:p.lightBody},dark:{defs:p.defs,body:p.darkBody}});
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
    '</style><h2>Fan geometry finalists — shoulder + scallop tuning ('+mode+')</h2><div class="grid">';
  for(const e of variants){
    const small=[64,48,32,24,16].map(px=>'<span>'+svgOf(e,mode,px)+'<em>'+px+'</em></span>').join('');
    html+='<div class="card"><div class="name">'+e.name+'</div><div class="desc">'+e.desc+'</div><div class="row"><div class="big">'+svgOf(e,mode,140)+'</div><div class="sizes">'+small+'</div></div></div>';
  }
  html+='</div>'; return html;
}
fs.writeFileSync(path.join(OUT,'proto6-light.html'),page('light'));
fs.writeFileSync(path.join(OUT,'proto6-dark.html'),page('dark'));
console.log('ok');
