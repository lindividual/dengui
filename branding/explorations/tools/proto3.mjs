import fs from 'node:fs';
import path from 'node:path';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const OUT = path.join(HERE, '..', 'build');

const INK='#0E1B2A', PAPER='#F4E7CE', AMBER='#FFB13B', VERM='#E2532A', BRASS='#E8A23C';
const H={x:21.5,y:32}, TOP=8, BOT=56, TIP=56, FLAT=34;
const D2R=Math.PI/180;

// boundary of D bowl (right of stem) sampled densely
const B=[]; const push=(x,y)=>B.push([x,y]);
const cubic=(p0,p1,p2,p3,t)=>{const u=1-t;return[u*u*u*p0[0]+3*u*u*t*p1[0]+3*u*t*t*p2[0]+t*t*t*p3[0],u*u*u*p0[1]+3*u*u*t*p1[1]+3*u*t*t*p2[1]+t*t*t*p3[1]];};
for(let i=0;i<=10;i++) push(H.x+(FLAT-H.x)*i/10, TOP);
for(let i=0;i<=80;i++) push(...cubic([FLAT,TOP],[47,TOP],[TIP,17],[TIP,32],i/80));
for(let i=0;i<=80;i++) push(...cubic([TIP,32],[TIP,47],[47,BOT],[FLAT,BOT],i/80));
for(let i=0;i<=10;i++) push(FLAT-(FLAT-H.x)*i/10, BOT);
for(let i=0;i<=8;i++) push(H.x, BOT-(BOT-TOP)*i/8);

function rayHit(theta){
  const dx=Math.cos(theta), dy=Math.sin(theta); let best=-1;
  for(let i=0;i<B.length-1;i++){
    const [ax,ay]=B[i], [bx,by]=B[i+1]; const ex=bx-ax, ey=by-ay; const den=dx*ey-dy*ex;
    if(Math.abs(den)<1e-10) continue;
    const t=((ax-H.x)*ey-(ay-H.y)*ex)/den, u=((ax-H.x)*dy-(ay-H.y)*dx)/den;
    if(t>1e-4 && u>=-1e-6 && u<=1+1e-6 && t>best) best=t;
  }
  return best;
}
const n=v=>Math.round(v*100)/100;
const P=(theta,t)=>{const p=[H.x+Math.cos(theta)*t,H.y+Math.sin(theta)*t];return n(p[0])+' '+n(p[1]);};
const deg=a=>a*D2R;

// scalloped petal bowl: flat shoulders at -90..-80 and 80..90, petals between given crease angles
function petalBowl(creaseAngles, bulge=0.085){
  const span=creaseAngles; // e.g. [-80,-52,-20,20,52,80]
  let d='M'+H.x+' '+TOP;
  // shoulder to first crease point (flat top)
  const p0=rayHit(deg(span[0])); d+='L'+P(deg(span[0]),p0);
  for(let i=0;i<span.length-1;i++){
    const a=deg(span[i]), b=deg(span[i+1]), m=(a+b)/2;
    const ta=rayHit(a), tb=rayHit(b), tm=rayHit(m);
    const c=[H.x+Math.cos(m)*tm*(1+bulge), H.y+Math.sin(m)*tm*(1+bulge)];
    d+='Q'+n(c[0])+' '+n(c[1])+' '+P(b,tb);
  }
  const pEnd=rayHit(deg(span[span.length-1]));
  d+='L'+P(deg(span[span.length-1]),pEnd);
  d+='L'+H.x+' '+(BOT)+'Z';
  return d;
}
function creaseWedge(thetaDeg, halfDeg, rim=0){
  const th=deg(thetaDeg), a=deg(halfDeg);
  const t1=rayHit(th-a)-rim, t2=rayHit(th+a)-rim, tm=rayHit(th)-rim*.25;
  return 'M'+H.x+' '+H.y+'L'+P(th-a,t1)+'Q'+P(th,tm*1.12)+' '+P(th+a,t2)+'Z';
}

const SPINE=(fill=INK, w=13.5, x=8, y=7, h=50, r=3.4)=>'<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+r+'" fill="'+fill+'"/>';
const PIN=(fill=BRASS, r=2.5, ring='')=>'<circle cx="'+H.x+'" cy="'+H.y+'" r="'+(r+0.7)+'" fill="'+ring+'"/><circle cx="'+H.x+'" cy="'+H.y+'" r="'+r+'" fill="'+fill+'"/>';

function amberGrad(id, stops){
  return '<radialGradient id="g'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="36">'+
    '<stop offset="0" stop-color="'+(stops?.[0]||'#FFF6E2')+'"/><stop offset=".16" stop-color="'+(stops?.[1]||'#FFE1A4')+'"/>'+
    '<stop offset=".48" stop-color="'+(stops?.[2]||'#FFBE58')+'"/><stop offset=".8" stop-color="'+(stops?.[3]||'#FFB13B')+'"/>'+
    '<stop offset="1" stop-color="'+(stops?.[4]||'#F0992C')+'"/></radialGradient>';
}
function paperGrad(id){
  return '<radialGradient id="p'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="34">'+
    '<stop offset="0" stop-color="#FFF8EA"/><stop offset=".3" stop-color="#F9EDD6"/><stop offset="1" stop-color="'+PAPER+'"/></radialGradient>';
}

const variants=[];

// V1 amber petals, ink creases, ink cover
{
  const id='v1';
  const bowl=petalBowl([-80,-52,-20,20,52,80], .085);
  let defs=amberGrad(id);
  let body='<path d="'+bowl+'" fill="url(#g'+id+')"/>';
  for(const a of [-80,-52,-20,20,52,80]) body+='<path d="'+creaseWedge(a,1.5)+'" fill="'+INK+'"/>';
  body+=PIN('#FFF1D2',2.5,INK);
  // cut creases should not erase rim? fine
  let light=SPINE(INK)+body;
  let dark=SPINE(PAPER)+body;
  variants.push({name:'V1 · Amber Petals',desc:'Scalloped petal fan, ink creases, ink/pine cover, brass pin',light:{defs,body:light},dark:{defs,body:dark}});
}
// V2 paper petals, ink outline + creases, glow
{
  const id='v2';
  const bowl=petalBowl([-80,-52,-20,20,52,80], .085);
  let defs=paperGrad(id)+ '<clipPath id="c'+id+'"><path d="'+bowl+'"/></clipPath>' +
    '<radialGradient id="h'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="20"><stop offset="0" stop-color="#FFC15A" stop-opacity=".95"/><stop offset=".5" stop-color="#FFB13B" stop-opacity=".45"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
  let body='<path d="'+bowl+'" fill="url(#p'+id+')"/>';
  body+='<circle cx="'+H.x+'" cy="'+H.y+'" r="22" fill="url(#h'+id+')" clip-path="url(#c'+id+')"/>';
  for(const a of [-80,-52,-20,20,52,80]) body+='<path d="'+creaseWedge(a,1.5)+'" fill="'+INK+'"/>';
  body+='<path d="'+bowl+'" fill="none" stroke="'+INK+'" stroke-width="2.2" stroke-linejoin="round"/>';
  body+=PIN(BRASS,2.6,'#FFF3DB');
  let light=SPINE(INK)+body;
  let dark=SPINE(PAPER)+body;
  variants.push({name:'V2 · Paper Petals',desc:'Cream paper fan with ink edge + creases, amber hinge glow',light:{defs,body:light},dark:{defs,body:dark}});
}
// V3 ink petals with amber creases (gutter glow)
{
  const id='v3';
  const bowl=petalBowl([-80,-52,-20,20,52,80], .085);
  let defs=amberGrad(id);
  let body='<path d="'+bowl+'" fill="'+INK+'"/>';
  for(const a of [-52,-20,20,52]) body+='<path d="'+creaseWedge(a,2.0)+'" fill="url(#g'+id+')"/>';
  body+='<circle cx="'+H.x+'" cy="'+H.y+'" r="3.4" fill="url(#g'+id+')"/>';
  body+=PIN(BRASS,2.2); // brass pin on glow
  let light=SPINE(INK)+body;
  // dark: paper bowl + amber cuts + paper spine? test amber glow on dark
  let darkBody='<path d="'+bowl+'" fill="'+PAPER+'"/>';
  for(const a of [-52,-20,20,52]) darkBody+='<path d="'+creaseWedge(a,2.0)+'" fill="url(#g'+id+')"/>';
  darkBody+='<circle cx="'+H.x+'" cy="'+H.y+'" r="3.4" fill="url(#g'+id+')"/>';
  darkBody+=PIN(BRASS,2.2,'#FFF3DB');
  let dark=SPINE(PAPER)+darkBody;
  variants.push({name:'V3 · Gutter Glow Petals',desc:'Ink petal bowl, amber light through creases, brass pin',light:{defs,body:light},dark:{defs,body:dark}});
}
// V4 ink petals + more crease light + rim
{
  const id='v4';
  const bowl=petalBowl([-80,-52,-20,20,52,80], .085);
  let defs=amberGrad(id);
  let body='<path d="'+bowl+'" fill="'+INK+'"/>';
  for(const a of [-80,-52,-20,20,52,80]) body+='<path d="'+creaseWedge(a,1.4,2.0)+'" fill="url(#g'+id+')"/>';
  body+='<circle cx="'+H.x+'" cy="'+H.y+'" r="3.2" fill="url(#g'+id+')"/>';
  body+=PIN(BRASS,2.2);
  let light=SPINE(INK)+body;
  let darkBody='<path d="'+bowl+'" fill="'+PAPER+'"/>';
  for(const a of [-80,-52,-20,20,52,80]) darkBody+='<path d="'+creaseWedge(a,1.4,2.0)+'" fill="#F09A2C"/>';
  darkBody+='<circle cx="'+H.x+'" cy="'+H.y+'" r="3.2" fill="#F09A2C"/>';
  darkBody+=PIN(BRASS,2.2,'#FFF3DB');
  variants.push({name:'V4 · Glow Creases, closed',desc:'Cuts stop short of outer edge; keeps D rim solid',light:{defs,body:light},dark:{defs,body:SPINE(PAPER)+darkBody}});
}

function svgOf(e,mode,size=0){
  const d=mode==='light'?e.light:e.dark;
  return '<svg xmlns="http://www.w3.org/2000/svg"'+(size?' width="'+size+'" height="'+size+'"':'')+' viewBox="0 0 64 64"><defs>'+d.defs+'</defs>'+d.body+'</svg>';
}
function page(mode){
  let html='<!doctype html><meta charset="utf-8"><style>'+
    'body{margin:0;background:'+(mode==='light'?'#fbf7ef':'#0B111A')+';font:13px -apple-system,Inter,sans-serif;color:'+(mode==='light'?INK:PAPER)+';padding:24px}'+
    'h2{margin:0 0 16px;font-size:18px;font-weight:650;letter-spacing:-.02em}'+
    '.grid{display:grid;grid-template-columns:repeat(2,1fr);gap:16px}'+
    '.card{background:'+(mode==='light'?'#fff':'#121B28')+';border:1px solid '+(mode==='light'?'#e4e2dc':'#2b3646')+';border-radius:14px;padding:14px 16px 16px}'+
    '.name{font-weight:650;font-size:13.5px;margin-bottom:2px}.desc{opacity:.65;font-size:11.5px;margin-bottom:10px}'+
    '.row{display:flex;align-items:center;gap:20px}.big{flex:none}.sizes{display:flex;align-items:flex-end;gap:12px}'+
    '.sizes > span{display:inline-flex;flex-direction:column;align-items:center;gap:4px}.sizes em{font-style:normal;font-size:9px;opacity:.45}'+
    '</style><h2>Petal-fan D — petal / paper / glow ('+mode+')</h2><div class="grid">';
  for(const e of variants){
    const small=[64,48,32,24,16].map(px=>'<span>'+svgOf(e,mode,px)+'<em>'+px+'</em></span>').join('');
    html+='<div class="card"><div class="name">'+e.name+'</div><div class="desc">'+e.desc+'</div><div class="row"><div class="big">'+svgOf(e,mode,190)+'</div><div class="sizes">'+small+'</div></div></div>';
  }
  html+='</div>'; return html;
}
fs.writeFileSync(path.join(OUT,'proto3-light.html'),page('light'));
fs.writeFileSync(path.join(OUT,'proto3-dark.html'),page('dark'));
console.log('ok');
