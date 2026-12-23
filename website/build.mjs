import fs from 'node:fs';
import {execFileSync} from 'node:child_process';
import {homedir} from 'node:os';
import {fileURLToPath} from 'node:url';
import {build} from 'esbuild';
import compiler from '@moonbit/moonc-worker';
import {compile} from './compiler.js';
import {samples} from './public/samples.js';

process.chdir(fileURLToPath(new URL('.',import.meta.url)));
const read = file => fs.readFileSync(file,'utf8');
const std = process.env.MOON_CORE || (process.env.MOON_HOME || homedir()+'/.moon')+'/lib/core';
const host = process.env.DENGUI_WEB_BUILD || '../_build/js/release/build/hosts/web';
const site = process.env.DENGUI_SITE_BUILD || '../_build/js/release/build/website/site/site.js';
if (!process.env.DENGUI_SITE_BUILD) {
  execFileSync('moon',['build','--release','--target','js','website/site'],{cwd:'..',stdio:'inherit'});
}
if (!process.env.DENGUI_WEB_BUILD) {
  for (const name of ['semantic','measured']) {
    execFileSync('moon',['build','--release','--target','js','hosts/web/'+name],{cwd:'..',stdio:'inherit'});
  }
}
fs.cpSync('public','dist',{recursive:true});
await build({entryPoints:[site],minify:true,format:'esm',outfile:'dist/site.js'});
for (const name of ['semantic','measured']) fs.copyFileSync(host+'/'+name+'/'+name+'.js','dist/'+name+'.js');
for (const file of ['deng-core.js','deng-wire-binary.js','deng-semantic-protocol.generated.js','deng-keyed.js','deng-icons.js','deng-graphic.js','deng-composition.js','deng-navigation.mjs','deng-semantic-models.js','deng-semantic-controls.js','deng-semantic.css','deng-semantic.js']) fs.copyFileSync('../hosts/web/'+file,'dist/'+file);
fs.copyFileSync('../LICENSE','dist/LICENSE.txt');
fs.copyFileSync(std+'/LICENSE','dist/core-license.txt');
fs.copyFileSync('../docs/assets/reading-layout.png','dist/reading.png');
await build({entryPoints:['compiler.js'],bundle:true,minify:true,format:'esm',outfile:'dist/compiler.js',platform:'browser',external:['node:*','fs','constants','child_process','tty','os','path','crypto','module']});

// Compile standard libraries and dengui with the exact compiler used in the
// worker. Binary interfaces from a different moonc release are incompatible.
const libs = new Map();
const target = 'wasm-gc';
function library(pkg) {
  if (libs.has(pkg)) return libs.get(pkg);
  const root = pkg.startsWith('moonbitlang/') ? std+'/'+pkg.slice('moonbitlang/core/'.length) : '../'+pkg.slice(7);
  const cfg = read(root+'/moon.pkg').replace(/\/\/[^\n]*/g,'');
  const enabled = expr => !expr || expr.includes(target) !== expr.includes('not');
  const imports = [...cfg.matchAll(/(?:#cfg\((.*)\)\s*)?import\s*\{([^}]+)\}(\s+for "\w+")?/g)]
    .filter(m => !m[3] && enabled(m[1])).map(m => m[2]).join('\n');
  const miFiles = [...imports.matchAll(/"([^"]+)"(?:\s+@([\w/]+))?/g)]
    .map(([,dep,alias])=>[dep+'.mi'+(alias?':'+alias:''),library(dep).mi]);
  const targets = new Map([...cfg.matchAll(/"([^"]+\.mbt)"\s*:\s*\[([^\]]*)\]/g)].map(m=>[m[1],enabled(m[2])]));
  const mbtFiles = fs.readdirSync(root).filter(f => f.endsWith('.mbt') && !/_(wb)?test\.mbt$/.test(f) &&
    (targets.get(f) ?? !/\.(native|js|wasm)\.mbt$/.test(f))).map(f => [f,read(root+'/'+f)]);
  const stdMiFiles = [...libs.values()].filter(l=>l.pkg.startsWith('moonbitlang/')).map(l=>[l.pkg+'.mi',l.mi]);
  const {mi,core,diagnostics} = compiler.buildPackage({mbtFiles,miFiles,indirectImportMiFiles:[],stdMiFiles,
    target,pkg,pkgSources:[],isMain:false,errorFormat:'human',enableValueTracing:false,noOpt:false});
  if (!core) throw new Error(pkg+'\n'+diagnostics.filter(d=>!d.includes('Warning')).join('\n'));
  libs.set(pkg,{mi,core,pkg});
  return libs.get(pkg);
}
library('moonbitlang/core/prelude');
library('dengui/ui');
const list = [...libs.values()];
const index = list.map(l=>[l.pkg,l.mi.length,l.core.length]);
fs.writeFileSync('dist/libraries.bin',Buffer.concat([Buffer.from(JSON.stringify(index)+'\n'),...list.flatMap(l=>[l.mi,l.core])]));
for (const [name,[,source,mode]] of Object.entries(samples)) {
  const code = compile(source,list,mode === "layout");
  const module = new WebAssembly.Module(code);
  let output = '';
  const {exports} = new WebAssembly.Instance(module,{spectest:{print_char:c=>output+=String.fromCodePoint(c)}});
  exports._start();
  exports.render(0);
  if (!JSON.parse(output).sections.length) throw new Error('Empty example '+name);
  fs.writeFileSync('dist/'+name+'.wasm',code);
  console.log('Built '+name);
}
