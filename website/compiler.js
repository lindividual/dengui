import compiler from '@moonbit/moonc-worker';

// The editor supplies view(Int32). The only host import in compiled code
// is print_char. All application state travels through integer UI events.
export function compile(source, libs, layout = false) {
  const program = source + `
pub fn render(model : Int32) -> Unit {
  let page = ${layout ? 'view(model)' : '@ui.ui_screen("demo", Literal("Preview"), [@ui.ui_section("sample", view(model))])'}
  println(page.to_json_value().stringify())
}
fn main {}
`;
  const file = ({pkg,mi}) => [pkg+'.mi',mi];
  const build = compiler.buildPackage({
    mbtFiles:[['main.mbt',program]],
    miFiles:libs.filter(l => l.pkg.startsWith('dengui/')).map(file),
    stdMiFiles:libs.filter(l => l.pkg.startsWith('moonbitlang/')).map(file),
    indirectImportMiFiles:[], target:'wasm-gc',pkg:'demo',pkgSources:[],
    isMain:true,errorFormat:'human',enableValueTracing:false,noOpt:false,
  });
  if (!build.core) throw new Error(build.diagnostics.filter(d => !d.includes('Warning')).join('\n'));
  return compiler.linkCore({
    coreFiles:[...libs.map(l=>l.core),build.core],main:'demo',pkgSources:[],
    target:'wasm-gc',useJsBuiltinString:false,exportedFunctions:['render'],
    outputFormat:'wasm',testMode:false,debug:false,noOpt:false,sourceMap:false,
    sourceMapUrl:'',sources:{},stopOnMain:false,
  }).result;
}
