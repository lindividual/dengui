// A fresh worker for each run isolates the compiler and the WebAssembly heap.
let app, output;
async function load(source, sample, layout) {
  if (sample) return (await fetch('./'+sample+'.wasm')).arrayBuffer();
  const [{compile}, response] = await Promise.all([import('./compiler.js'),fetch('./libraries.bin')]);
  const bytes = new Uint8Array(await response.arrayBuffer());
  const end = bytes.indexOf(10);
  let offset = end+1;
  const read = n => bytes.subarray(offset,offset+=n);
  const libs = JSON.parse(new TextDecoder().decode(bytes.subarray(0,end)))
    .map(([pkg,a,b]) => ({pkg,mi:read(a),core:read(b)}));
  return compile(source,libs,layout);
}
self.onmessage = async ({data:{source,sample,model,layout}}) => {
  try {
    output = '';
    if (!app) {
      const code = await load(source,sample,layout);
      const {instance} = await WebAssembly.instantiate(code,{spectest:{print_char(c) {
        if (output.length > 500000) throw new Error('输出过长');
        output += String.fromCodePoint(c);
      }}});
      app = instance.exports;
      app._start();
    }
    app.render(model);
    postMessage({screen:JSON.parse(output.trim().split('\n').at(-1))});
  } catch (error) {
    postMessage({error:String(error.message || error).slice(0,3000)});
  }
};
