// Real WebGL Fragment Shader Hero for DengUI V3 `custom_slot("shader_hero")`.
// Driven live by the `shader_hero` slice:
// `{ preset: "liquid_aurora" | "prism_grid", taps: number, webgl_enabled: bool, progress: 0..1, offset_y: 0..300, hovered: 0..1 }`.

const VERT_SRC = `
attribute vec2 a_pos;
varying vec2 v_uv;
void main() {
  v_uv = a_pos * 0.5 + 0.5;
  gl_Position = vec4(a_pos, 0.0, 1.0);
}
`;

const FRAG_AURORA = `
precision mediump float;
varying vec2 v_uv;
uniform float u_time;
uniform float u_blur;
uniform float u_intensity;
uniform vec2 u_center;
uniform vec2 u_res;

void main() {
  vec2 uv = v_uv;
  vec2 p = uv - u_center;
  float aspect = u_res.x / max(u_res.y, 1.0);
  p.x *= aspect;

  float d = length(p);
  float blurNorm = clamp((u_blur - 2.0) / 16.0, 0.0, 1.0);
  float waveFreq = mix(6.0, 2.0, blurNorm);
  float wave1 = sin(uv.x * waveFreq + u_time * 1.1 + cos(uv.y * (waveFreq * 0.7) - u_time * 0.7));
  float wave2 = cos(uv.y * (waveFreq * 1.1) - u_time * 0.9 + sin(uv.x * (waveFreq * 0.8) + u_time * 0.6));
  float glow = exp(-d * mix(3.4, 0.9, blurNorm));

  vec3 c1 = vec3(0.06, 0.10, 0.24);
  vec3 c2 = vec3(0.14, 0.45, 0.92);
  vec3 c3 = vec3(0.58, 0.22, 0.94);
  vec3 c4 = vec3(0.15, 0.95, 0.86);

  float energy = clamp((u_intensity - 0.55) / 0.45, 0.0, 1.0);
  vec3 col = mix(c1, c2, (0.5 + 0.5 * wave1) * mix(0.55, 1.0, energy));
  col = mix(col, c3, (0.35 + 0.35 * wave2) * mix(0.45, 0.95, energy));
  col += c4 * glow * mix(0.15, 1.15, energy);
  col = mix(col, vec3(0.72, 0.82, 0.98), blurNorm * 0.32);
  gl_FragColor = vec4(col, 0.95);
}
`;

const FRAG_PRISM = `
precision mediump float;
varying vec2 v_uv;
uniform float u_time;
uniform float u_blur;
uniform float u_intensity;
uniform vec2 u_center;
uniform vec2 u_res;

void main() {
  vec2 uv = v_uv;
  vec2 p = uv - u_center;
  float aspect = u_res.x / max(u_res.y, 1.0);
  p.x *= aspect;

  float blurNorm = clamp((u_blur - 2.0) / 16.0, 0.0, 1.0);
  float energy = clamp((u_intensity - 0.55) / 0.45, 0.0, 1.0);
  float ring = sin(length(p) * 18.0 - u_time * 2.4) * 0.5 + 0.5;
  float grid = smoothstep(0.90, 0.98, abs(sin(uv.x * 24.0))) +
               smoothstep(0.90, 0.98, abs(sin(uv.y * 12.0)));
  vec3 base = vec3(0.06, 0.08, 0.14);
  vec3 prism = 0.5 + 0.5 * cos(u_time + uv.xyx * 3.0 + vec3(0.0, 2.1, 4.2));
  vec3 col = mix(base, prism, (0.22 + 0.55 * ring) * mix(0.35, 1.25, energy));
  col += vec3(0.45, 0.85, 1.0) * grid * mix(0.32, 0.02, blurNorm);
  col = mix(col, vec3(0.65, 0.78, 0.96), blurNorm * 0.25);
  gl_FragColor = vec4(col, 0.96);
}
`;

export function evaluateHeroHostVars(vars = {}) {
  const progress = Math.max(0, Math.min(1, Number(vars["scroll:demo:progress"] ?? vars.progress ?? 0.2)));
  const offsetYRaw = Number(vars["scroll:demo:offset_y"] ?? vars.offset_y ?? 40);
  const hovered = Math.max(0, Math.min(1, Number(vars["interaction:hero:hovered"] ?? vars.hovered ?? 0)));

  const scale = 1.0 + hovered * 0.03;
  const offsetY = Math.max(-24, Math.min(0, -0.15 * offsetYRaw));
  const uBlur = 2.0 + progress * 16.0;
  const uIntensity = 0.55 + hovered * 0.45;

  return {
    transform: {
      scale: Number(scale.toFixed(4)),
      offset_y: Number(offsetY.toFixed(2)),
    },
    uniforms: {
      u_blur: Number(uBlur.toFixed(2)),
      u_intensity: Number(uIntensity.toFixed(3)),
    },
  };
}

function normalizeSlice(slice) {
  const s = slice && typeof slice === "object" ? slice : {};
  return {
    preset: s.preset === "prism_grid" ? "prism_grid" : "liquid_aurora",
    taps: Number.isFinite(Number(s.taps)) ? Math.max(0, Math.round(Number(s.taps))) : 0,
    webgl_enabled: s.webgl_enabled !== false,
    progress: Number.isFinite(Number(s.progress)) ? Number(s.progress) : 0.2,
    offset_y: Number.isFinite(Number(s.offset_y)) ? Number(s.offset_y) : 40,
    hovered: Number.isFinite(Number(s.hovered)) ? Number(s.hovered) : 0,
  };
}

export function mountShaderHero(container, initialSlice = {}) {
  let state = normalizeSlice(initialSlice);
  let blur = 5.2;
  let intensity = 0.55;
  let cx = 0.5;
  let cy = 0.5;
  let canvas = null;
  let gl = null;
  let prog = null;
  let rafId = 0;
  let start = performance.now();
  let disposed = false;

  container.style.position = "relative";
  container.style.overflow = "hidden";
  container.style.isolation = "isolate";
  container.style.display = "flex";
  container.style.flexDirection = "column";
  container.style.justifyContent = "center";
  container.style.padding = "24px";
  container.style.color = "#f8fafc";
  container.style.userSelect = "none";
  container.style.cursor = "pointer";
  container.style.transition = "transform 140ms ease-out";
  container.style.willChange = "transform";
  container.innerHTML = "";

  const doc = container.ownerDocument;
  const fallbackEl = doc.createElement("div");
  fallbackEl.className = "du-shader-fallback";
  container.appendChild(fallbackEl);

  const content = doc.createElement("div");
  content.style.cssText = "position:relative;z-index:1;display:flex;flex-direction:column;gap:6px;pointer-events:none;";

  const topRow = doc.createElement("div");
  topRow.style.cssText = "display:flex;align-items:center;justify-content:space-between;gap:12px;";

  const titleEl = doc.createElement("div");
  titleEl.style.cssText = "font-size:20px;font-weight:700;letter-spacing:-0.02em;";

  const badgeEl = doc.createElement("span");
  badgeEl.style.cssText =
    "font-size:11px;font-weight:600;padding:3px 9px;border-radius:999px;" +
    "background:rgba(15,23,42,0.45);border:1px solid rgba(255,255,255,0.24);";

  const subEl = doc.createElement("div");
  subEl.style.cssText = "font-size:13px;color:rgba(248,250,252,0.88);";

  topRow.appendChild(titleEl);
  topRow.appendChild(badgeEl);
  content.appendChild(topRow);
  content.appendChild(subEl);
  container.appendChild(content);

  let lastPreset = null;
  let lastWebgl = null;

  const updateLabels = () => {
    titleEl.textContent = `GPU Shader: ${state.preset}`;
    subEl.textContent = `点击卡片计数：${state.taps}（移动鼠标控制 u_center，拖动右侧滑块模拟 HostVar）`;
    badgeEl.textContent = gl ? "WebGL" : "CSS Fallback";
  };

  const applyFallbackStyle = () => {
    const blurPx = Math.max(0, (blur - 2.0) * 0.55);
    fallbackEl.style.background =
      state.preset === "prism_grid"
        ? `radial-gradient(circle at ${(cx * 100).toFixed(1)}% ${((1 - cy) * 100).toFixed(1)}%, rgba(56,189,248,0.65), rgba(139,92,246,0.45) 45%, #0f172a 90%)`
        : `radial-gradient(circle at ${(cx * 100).toFixed(1)}% ${((1 - cy) * 100).toFixed(1)}%, rgba(45,212,191,0.55), rgba(37,99,235,0.65) 42%, #1e1b4b 92%)`;
    fallbackEl.style.filter = blurPx > 0.1 ? `blur(${blurPx.toFixed(1)}px)` : "";
    fallbackEl.style.opacity = gl ? "0" : "1";
  };

  const applyCanvasBlur = () => {
    if (!canvas) return;
    const blurPx = Math.max(0, (blur - 2.0) * 0.45);
    canvas.style.filter = blurPx > 0.1 ? `blur(${blurPx.toFixed(1)}px)` : "";
  };

  const stopGL = () => {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
    if (canvas) {
      canvas.remove();
      canvas = null;
    }
    gl = null;
    prog = null;
  };

  const startGL = () => {
    stopGL();
    lastPreset = state.preset;
    lastWebgl = state.webgl_enabled;
    if (!state.webgl_enabled) {
      applyFallbackStyle();
      updateLabels();
      return;
    }
    canvas = doc.createElement("canvas");
    canvas.className = "du-shader-canvas";
    container.prepend(canvas);
    gl = canvas.getContext("webgl", { alpha: true, antialias: true });
    if (!gl) {
      canvas.remove();
      canvas = null;
      applyFallbackStyle();
      updateLabels();
      return;
    }

    const compile = (type, src) => {
      const sh = gl.createShader(type);
      gl.shaderSource(sh, src);
      gl.compileShader(sh);
      return sh;
    };

    prog = gl.createProgram();
    gl.attachShader(prog, compile(gl.VERTEX_SHADER, VERT_SRC));
    gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, state.preset === "prism_grid" ? FRAG_PRISM : FRAG_AURORA));
    gl.linkProgram(prog);
    gl.useProgram(prog);

    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
    const posLoc = gl.getAttribLocation(prog, "a_pos");
    gl.enableVertexAttribArray(posLoc);
    gl.vertexAttribPointer(posLoc, 2, gl.FLOAT, false, 0, 0);

    const locTime = gl.getUniformLocation(prog, "u_time");
    const locBlur = gl.getUniformLocation(prog, "u_blur");
    const locIntensity = gl.getUniformLocation(prog, "u_intensity");
    const locCenter = gl.getUniformLocation(prog, "u_center");
    const locRes = gl.getUniformLocation(prog, "u_res");

    start = performance.now();
    applyCanvasBlur();
    applyFallbackStyle();
    updateLabels();

    const renderFrame = (now) => {
      if (disposed || !gl || !canvas) return;
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const w = Math.max(1, Math.round(container.clientWidth * dpr));
      const h = Math.max(1, Math.round(container.clientHeight * dpr));
      if (canvas.width !== w || canvas.height !== h) {
        canvas.width = w;
        canvas.height = h;
        gl.viewport(0, 0, w, h);
      }
      gl.useProgram(prog);
      gl.uniform1f(locTime, (now - start) / 1000);
      gl.uniform1f(locBlur, blur);
      gl.uniform1f(locIntensity, intensity);
      gl.uniform2f(locCenter, cx, cy);
      gl.uniform2f(locRes, w, h);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
      rafId = requestAnimationFrame(renderFrame);
    };
    rafId = requestAnimationFrame(renderFrame);
  };

  const applyVars = (vars) => {
    const evaluated = evaluateHeroHostVars(vars);
    blur = evaluated.uniforms.u_blur;
    intensity = evaluated.uniforms.u_intensity;
    container.style.transform = `translateY(${evaluated.transform.offset_y}px) scale(${evaluated.transform.scale})`;
    applyCanvasBlur();
    applyFallbackStyle();
    return evaluated;
  };

  const onMove = (e) => {
    const rect = container.getBoundingClientRect();
    if (rect.width > 0 && rect.height > 0) {
      cx = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
      cy = Math.max(0, Math.min(1, 1.0 - (e.clientY - rect.top) / rect.height));
      if (!gl) applyFallbackStyle();
    }
  };
  container.addEventListener("pointermove", onMove);

  applyVars(state);
  startGL();

  return {
    update(nextSlice) {
      state = normalizeSlice(nextSlice);
      if (state.preset !== lastPreset || state.webgl_enabled !== lastWebgl) {
        startGL();
      } else {
        updateLabels();
      }
      return applyVars(state);
    },
    updateVars(vars) {
      return applyVars(vars);
    },
    dispose() {
      disposed = true;
      stopGL();
      container.removeEventListener("pointermove", onMove);
      fallbackEl.remove();
      content.remove();
    },
  };
}
