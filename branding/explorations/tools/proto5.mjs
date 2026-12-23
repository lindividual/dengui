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

// scalloped petal bowl with rounded bumps and valley notches
function petalBowl2(creases, notch=2.0, bulge=0.12){
  const pts = creases.map(a=>{const th=deg(a); const r=rayHit(th)-notch; return p=>[H.x+Math.cos(th)*r,H.y+Math.sin(th)*r];});
  let d='M'+H.x+' '+TOP;
  const v0=pts[0]();
  d+='L'+n(v0[0])+' '+n(v0[1]);
  for(let i=0;i<creases.length-1;i++){
    const a=deg(creases[i]), b=deg(creases[i+1]), m=(a+b)/2;
    const tm=rayHit(m)*(1+bulge);
    const c=[H.x+Math.cos(m)*tm, H.y+Math.sin(m)*tm];
    const vb=pts[i+1]();
    d+='Q'+n(c[0])+' '+n(c[1])+' '+n(vb[0])+' '+n(vb[1]);
  }
  const vlast=pts[pts.length-1]();
  d+='L'+n(vlast[0])+' '+n(vlast[1])+'L'+H.x+' '+BOT+'Z';
  return d;
}
function creaseWedge(thetaDeg,halfDeg,rim=0){const th=deg(thetaDeg),a=deg(halfDeg); const t1=rayHit(th-a)-rim,t2=rayHit(th+a)-rim,tm=rayHit(th)-rim*.25; return 'M'+H.x+' '+H.y+'L'+P(th-a,t1)+'Q'+P(th,tm*1.12)+' '+P(th+a,t2)+'Z';}
function amberGrad(id, stops){const s=stops||['#FFF6E2','#FFE1A4','#FFBE58',AMBER,'#F0992C']; return '<radialGradient id="g'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="36"><stop offset="0" stop-color="'+s[0]+'"/><stop offset=".16" stop-color="'+s[1]+'"/><stop offset=".48" stop-color="'+s[2]+'"/><stop offset=".8" stop-color="'+s[3]+'"/><stop offset="1" stop-color="'+s[4]+'"/></radialGradient>';}
function paperGrad(id){return '<radialGradient id="p'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="34"><stop offset="0" stop-color="#FFF8EA"/><stop offset=".3" stop-color="#F9EDD6"/><stop offset="1" stop-color="'+PAPER+'"/></radialGradient>';}
function litPaperGrad(id, r0=0.0){return '<radialGradient id="lp'+id+'" gradientUnits="userSpaceOnUse" cx="'+H.x+'" cy="'+H.y+'" r="34"><stop offset="0" stop-color="#FFD98A"/><stop offset=".30" stop-color="#FFC56A"/><stop offset=".52" stop-color="#F8E6C0"/><stop offset=".8" stop-color="'+PAPER+'"/><stop offset="1" stop-color="#EFDDBD"/></radialGradient>';}

const CREASES=[-80,-52,-20,20,52,80];
const variants=[];
const cover=(fill=INK, y=6.8, h=50.4)=>'<rect x="8" y="'+y+'" width="13.5" height="'+h+'" rx="3.5" fill="'+fill+'"/>';
const pin=(fill, ring, r=2.4)=>'<circle cx="'+H.x+'" cy="'+H.y+'" r="'+(r+0.9)+'" fill="'+ring+'"/><circle cx="'+H.x+'" cy="'+H.y+'" r="'+r+'" fill="'+fill+'"/>';

function addFan(name, desc, light, dark){variants.push({name,desc,light,dark});}

// P1 pure paper
{
  const id='p1';
  const bowl=petalBowl2(CREASES, 2.0, .12);
  let defs=paperGrad(id)+'<clipPath id="c'+id+'"><path d="'+bowl+'"/></clipPath><radialGradient id="h'+id+'" gradientUnits="userSpaceOnUse" cx="21.5" cy="32" r="20"><stop offset="0" stop-color="#FFC15A" stop-opacity=".95"/><stop offset=".45" stop-color="#FFB13B" stop-opacity=".5"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
  let body='<path d="'+bowl+'" fill="url(#p'+id+')"/><circle cx="21.5" cy="32" r="22" fill="url(#h'+id+')" clip-path="url(#c'+id+')"/>';
  for(const a of CREASES) body+='<path d="'+creaseWedge(a,1.5)+'" fill="'+INK+'"/>';
  body+='<path d="'+bowl+'" fill="none" stroke="'+INK+'" stroke-width="2.3" stroke-linejoin="round"/>';
  let light=cover(INK)+body+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+body+pin(BRASS,'#FFF3D8',2.2);
  addFan('P1 · Paper Fan (pure paper)','Cream scalloped petals, ink contour + creases, warm hinge glow',{defs,body:light},{defs,body:dark});
}
// P2 lit paper
{
  const id='p2';
  const bowl=petalBowl2(CREASES, 2.0, .12);
  let defs=litPaperGrad(id)+'<clipPath id="c'+id+'"><path d="'+bowl+'"/></clipPath><radialGradient id="h'+id+'" gradientUnits="userSpaceOnUse" cx="21.5" cy="32" r="26"><stop offset="0" stop-color="#FFD27A" stop-opacity="1"/><stop offset=".5" stop-color="#FFB13B" stop-opacity=".55"/><stop offset="1" stop-color="#FFB13B" stop-opacity="0"/></radialGradient>';
  let body='<path d="'+bowl+'" fill="url(#lp'+id+')"/><circle cx="21.5" cy="32" r="27" fill="url(#h'+id+')" clip-path="url(#c'+id+')"/>';
  for(const a of CREASES) body+='<path d="'+creaseWedge(a,1.5)+'" fill="'+INK+'"/>';
  body+='<path d="'+bowl+'" fill="none" stroke="'+INK+'" stroke-width="2.3" stroke-linejoin="round"/>';
  let light=cover(INK)+body+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+body+pin('#FFF3D8',INK,2.2);
  addFan('P2 · Paper Fan (lamplit)','Cream paper petals with amber light rising from the gutter; ink contour',{defs,body:light},{defs,body:dark});
}
// P3 amber petals
{
  const id='p3';
  const bowl=petalBowl2(CREASES, 2.0, .12);
  let defs=amberGrad(id);
  let body='<path d="'+bowl+'" fill="url(#g'+id+')"/>';
  for(const a of CREASES) body+='<path d="'+creaseWedge(a,1.6)+'" fill="'+INK+'"/>';
  let light=cover(INK)+body+pin('#FFF3D8',INK,2.2);
  let dark=cover(PAPER)+body+pin('#FFF3D8',INK,2.2);
  addFan('P3 · Amber Fan (lit)','Amber gradient petal fan, ink creases and cover, cream hinge pin',{defs,body:light},{defs,body:dark});
}
// P4 gutter glow
{
  const id='p4';
  const bowl=petalBowl2(CREASES, 2.0, .12);
  let defs=amberGrad(id);
  let body='<path d="'+bowl+'" fill="'+INK+'"/>';
  for(const a of [-52,-20,20,52]) body+='<path d="'+creaseWedge(a,2.4)+'" fill="url(#g'+id+')"/>';
  body+='<circle cx="21.5" cy="32" r="3.6" fill="url(#g'+id+')"/>';
  let light=cover(INK)+body+pin(BRASS,INK,2.0);
  let darkBody='<path d="'+bowl+'" fill="'+PAPER+'"/>';
  for(const a of [-52,-20,20,52]) darkBody+='<path d="'+creaseWedge(a,2.2)+'" fill="url(#g'+id+')"/>';
  darkBody+='<circle cx="21.5" cy="32" r="3.4" fill="url(#g'+id+')"/>'+pin(BRASS,'#FFF3D8',2.0);
  addFan('P4 · Gutter Glow','Ink petals, amber light through blade gaps, brass pin (dark: cream petals)',{defs,body:light},{defs,body:cover(PAPER)+darkBody});
}

// P5 pleated: per-petal paths with alternating tones + gaps
{
  const id='p5';
  const bowl=petalBowl2(CREASES, 2.0, .12);
  // We'll fake pleats with the ink creases + a warm outer-rim color: amber core, deeper amber edge
  let defs=amberGrad(id,['#FFF6E2','#FFE1A4','#FFC163','#FFB13B','#E88925']);
  let body='<path d="'+bowl+'" fill="url(#g'+id+')"/>';
  for(const a of [-80,-52,-20,20,52,80]) body+='<path d="'+creaseWedge(a,2.4)+'" fill="'+INK+'"/>';
  body+='<circle cx="21.5" cy="32" r="3.6" fill="#FFF3D8"/>';
  let light=cover(INK)+body+pin(INK,INK,1.8);
  addFan('P5 · Amber Fan, bold creases','Wider ink creases (2.4deg) make the page fan read at 64px',{defs,body:light},{defs,body:light.replace(cover(INK),cover(PAPER))});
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
    '</style><h2>Petal fan refinement — paper / lamplit / amber / gutter glow ('+mode+')</h2><div class="grid">';
  for(const e of variants){
    const small=[64,48,32,24,16].map(px=>'<span>'+svgOf(e,mode,px)+'<em>'+px+'</em></span>').join('');
    html+='<div class="card"><div class="name">'+e.name+'</div><div class="desc">'+e.desc+'</div><div class="row"><div class="big">'+svgOf(e,mode,190)+'</div><div class="sizes">'+small+'</div></div></div>';
  }
  html+='</div>'; return html;
}
fs.writeFileSync(path.join(OUT,'proto5-light.html'),page('light'));
fs.writeFileSync(path.join(OUT,'proto5-dark.html'),page('dark'));
console.log('ok');
