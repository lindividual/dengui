// Zero-primitive 3D viewport renderer for DengUI V3 `custom_slot("wgl_viewport")`.
// Driven live by the `wgl_scene` slice: `{ speed: 0..100, wireframe: bool, shader: "PBR" | "Normals" | "Depth" }`.
// Uses WebGL2 (or WebGL1) when available, with automatic 2D Canvas 3D-projected fallback.

const CUBE_VERTS = [
  [-1, -1, -1], [ 1, -1, -1], [ 1,  1, -1], [-1,  1, -1],
  [-1, -1,  1], [ 1, -1,  1], [ 1,  1,  1], [-1,  1,  1],
];

const CUBE_FACES = [
  { idx: [0, 3, 2, 1], normal: [ 0,  0, -1] }, // back
  { idx: [4, 5, 6, 7], normal: [ 0,  0,  1] }, // front
  { idx: [0, 1, 5, 4], normal: [ 0, -1,  0] }, // bottom
  { idx: [3, 7, 6, 2], normal: [ 0,  1,  0] }, // top
  { idx: [0, 4, 7, 3], normal: [-1,  0,  0] }, // left
  { idx: [1, 2, 6, 5], normal: [ 1,  0,  0] }, // right
];

function normalizeSlice(slice) {
  const s = slice && typeof slice === "object" ? slice : {};
  const rawSpeed = Number(s.speed);
  const speed = Number.isFinite(rawSpeed) ? Math.max(0, Math.min(100, rawSpeed)) : 45;
  const wireframe = Boolean(s.wireframe);
  const shader = s.shader === "Normals" || s.shader === "Depth" ? s.shader : "PBR";
  return { speed, wireframe, shader };
}

function rotatePoint(p, rx, ry) {
  const [x, y, z] = p;
  const cy = Math.cos(ry), sy = Math.sin(ry);
  const x1 = x * cy + z * sy;
  const z1 = -x * sy + z * cy;
  const cx = Math.cos(rx), sx = Math.sin(rx);
  const y2 = y * cx - z1 * sx;
  const z2 = y * sx + z1 * cx;
  return [x1, y2, z2];
}

function clamp01(v) {
  return Math.max(0, Math.min(1, v));
}

function mat4Perspective(fovRad, aspect, near, far) {
  const f = 1 / Math.tan(fovRad / 2);
  const nf = 1 / (near - far);
  return new Float32Array([
    f / aspect, 0, 0, 0,
    0, f, 0, 0,
    0, 0, (far + near) * nf, -1,
    0, 0, 2 * far * near * nf, 0,
  ]);
}

function mat4Model(rx, ry, tx, ty, tz) {
  const cx = Math.cos(rx), sx = Math.sin(rx);
  const cy = Math.cos(ry), sy = Math.sin(ry);
  return new Float32Array([
    cy,      sx * sy,  cx * sy, 0,
    0,       cx,      -sx,      0,
    -sy,     sx * cy,  cx * cy, 0,
    tx,      ty,       tz,      1,
  ]);
}

function compileShader(gl, type, source) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, source);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    const info = gl.getShaderInfoLog(sh) || "shader compile error";
    gl.deleteShader(sh);
    throw new Error(info);
  }
  return sh;
}

function createProgram(gl, vsSrc, fsSrc) {
  const vs = compileShader(gl, gl.VERTEX_SHADER, vsSrc);
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, fsSrc);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const info = gl.getProgramInfoLog(prog) || "program link error";
    gl.deleteProgram(prog);
    throw new Error(info);
  }
  return prog;
}

function buildCubeBuffers(gl) {
  const positions = [];
  const normals = [];
  const linePositions = [];
  for (const face of CUBE_FACES) {
    const [a, b, c, d] = face.idx;
    const tris = [a, b, c, a, c, d];
    for (const i of tris) {
      positions.push(...CUBE_VERTS[i]);
      normals.push(...face.normal);
    }
    const edges = [[a, b], [b, c], [c, d], [d, a]];
    for (const [u, v] of edges) {
      linePositions.push(...CUBE_VERTS[u], ...CUBE_VERTS[v]);
    }
  }
  const posBuf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, posBuf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(positions), gl.STATIC_DRAW);

  const normBuf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, normBuf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(normals), gl.STATIC_DRAW);

  const lineBuf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, lineBuf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(linePositions), gl.STATIC_DRAW);

  return { posBuf, normBuf, lineBuf, triCount: positions.length / 3, lineCount: linePositions.length / 3 };
}

function setupWebGL(canvas) {
  const gl = canvas.getContext("webgl2", { antialias: true, alpha: false }) ||
             canvas.getContext("webgl", { antialias: true, alpha: false });
  if (!gl) return null;
  const backend = typeof WebGL2RenderingContext !== "undefined" && gl instanceof WebGL2RenderingContext ? "WebGL2" : "WebGL";

  const vsSrc = `
    attribute vec3 aPosition;
    attribute vec3 aNormal;
    uniform mat4 uProjection;
    uniform mat4 uModel;
    varying vec3 vNormal;
    varying vec3 vViewPos;
    void main() {
      vec4 viewPos = uModel * vec4(aPosition, 1.0);
      vViewPos = viewPos.xyz;
      vNormal = normalize(mat3(uModel) * aNormal);
      gl_Position = uProjection * viewPos;
    }
  `;
  const fsSrc = `
    precision mediump float;
    varying vec3 vNormal;
    varying vec3 vViewPos;
    uniform int uShaderMode; // 0 = PBR, 1 = Normals, 2 = Depth
    uniform int uWireframe;
    void main() {
      if (uWireframe == 1) {
        gl_FragColor = vec4(0.22, 0.74, 0.97, 1.0);
        return;
      }
      vec3 N = normalize(vNormal);
      if (uShaderMode == 1) {
        gl_FragColor = vec4(N * 0.5 + 0.5, 1.0);
        return;
      }
      if (uShaderMode == 2) {
        float d = clamp((-vViewPos.z - 2.6) / 3.4, 0.0, 1.0);
        float tone = 1.0 - d;
        gl_FragColor = vec4(vec3(tone * 0.85, tone * 0.92, tone), 1.0);
        return;
      }
      vec3 V = normalize(-vViewPos);
      vec3 L1 = normalize(vec3(0.7, 0.9, 1.0));
      vec3 L2 = normalize(vec3(-0.8, -0.3, 0.5));
      float diff1 = max(dot(N, L1), 0.0);
      float diff2 = max(dot(N, L2), 0.0) * 0.35;
      vec3 H = normalize(L1 + V);
      float spec = pow(max(dot(N, H), 0.0), 42.0);
      float fresnel = pow(1.0 - max(dot(N, V), 0.0), 3.0);
      vec3 baseColor = vec3(0.16, 0.42, 0.92);
      vec3 rimColor = vec3(0.22, 0.80, 0.98);
      vec3 col = baseColor * (0.18 + diff1 * 0.85 + diff2) + vec3(1.0) * spec * 0.65 + rimColor * fresnel * 0.45;
      gl_FragColor = vec4(col, 1.0);
    }
  `;

  try {
    const program = createProgram(gl, vsSrc, fsSrc);
    const buffers = buildCubeBuffers(gl);
    const loc = {
      aPosition: gl.getAttribLocation(program, "aPosition"),
      aNormal: gl.getAttribLocation(program, "aNormal"),
      uProjection: gl.getUniformLocation(program, "uProjection"),
      uModel: gl.getUniformLocation(program, "uModel"),
      uShaderMode: gl.getUniformLocation(program, "uShaderMode"),
      uWireframe: gl.getUniformLocation(program, "uWireframe"),
    };
    gl.enable(gl.DEPTH_TEST);
    gl.enable(gl.CULL_FACE);

    return {
      backend,
      render(w, h, rx, ry, state) {
        gl.viewport(0, 0, w, h);
        gl.clearColor(0.059, 0.09, 0.165, 1.0);
        gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
        gl.useProgram(program);

        const proj = mat4Perspective(Math.PI / 3.2, Math.max(0.1, w / Math.max(1, h)), 0.1, 20);
        const model = mat4Model(rx, ry, 0, 0, -4.4);
        gl.uniformMatrix4fv(loc.uProjection, false, proj);
        gl.uniformMatrix4fv(loc.uModel, false, model);
        const mode = state.shader === "Normals" ? 1 : state.shader === "Depth" ? 2 : 0;
        gl.uniform1i(loc.uShaderMode, mode);

        if (state.wireframe) {
          gl.uniform1i(loc.uWireframe, 1);
          gl.bindBuffer(gl.ARRAY_BUFFER, buffers.lineBuf);
          gl.enableVertexAttribArray(loc.aPosition);
          gl.vertexAttribPointer(loc.aPosition, 3, gl.FLOAT, false, 0, 0);
          gl.disableVertexAttribArray(loc.aNormal);
          gl.drawArrays(gl.LINES, 0, buffers.lineCount);
        } else {
          gl.uniform1i(loc.uWireframe, 0);
          gl.bindBuffer(gl.ARRAY_BUFFER, buffers.posBuf);
          gl.enableVertexAttribArray(loc.aPosition);
          gl.vertexAttribPointer(loc.aPosition, 3, gl.FLOAT, false, 0, 0);
          gl.bindBuffer(gl.ARRAY_BUFFER, buffers.normBuf);
          gl.enableVertexAttribArray(loc.aNormal);
          gl.vertexAttribPointer(loc.aNormal, 3, gl.FLOAT, false, 0, 0);
          gl.drawArrays(gl.TRIANGLES, 0, buffers.triCount);
        }
      },
      dispose() {
        gl.deleteBuffer(buffers.posBuf);
        gl.deleteBuffer(buffers.normBuf);
        gl.deleteBuffer(buffers.lineBuf);
        gl.deleteProgram(program);
      },
    };
  } catch {
    return null;
  }
}

function setupCanvas2D(canvas) {
  const ctx = canvas.getContext("2d");
  if (!ctx) return null;
  return {
    backend: "Canvas2D",
    render(w, h, rx, ry, state) {
      ctx.fillStyle = "#0F172A";
      ctx.fillRect(0, 0, w, h);

      const transformed = CUBE_VERTS.map((v) => rotatePoint(v, rx, ry));
      const scale = Math.min(w, h) * 0.62;
      const dist = 4.2;
      const project = (p) => {
        const z = dist - p[2];
        const f = scale / Math.max(0.5, z);
        return [w * 0.5 + p[0] * f, h * 0.5 - p[1] * f, p[2]];
      };
      const projected = transformed.map(project);

      const faces = CUBE_FACES.map((face) => {
        const rn = rotatePoint(face.normal, rx, ry);
        const avgZ = face.idx.reduce((acc, i) => acc + transformed[i][2], 0) / face.idx.length;
        return { face, rn, avgZ };
      });
      faces.sort((a, b) => a.avgZ - b.avgZ);

      const lx = 0.52, ly = 0.66, lz = 0.54;
      for (const item of faces) {
        if (!state.wireframe && item.rn[2] <= 0) continue;
        const pts = item.face.idx.map((i) => projected[i]);
        ctx.beginPath();
        ctx.moveTo(pts[0][0], pts[0][1]);
        for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1]);
        ctx.closePath();

        if (state.wireframe) {
          ctx.strokeStyle = "#38BDF8";
          ctx.lineWidth = Math.max(1.2, w * 0.003);
          ctx.stroke();
        } else {
          let fill = "#2563EB";
          if (state.shader === "Normals") {
            const r = Math.round(clamp01(item.rn[0] * 0.5 + 0.5) * 255);
            const g = Math.round(clamp01(item.rn[1] * 0.5 + 0.5) * 255);
            const b = Math.round(clamp01(item.rn[2] * 0.5 + 0.5) * 255);
            fill = `rgb(${r}, ${g}, ${b})`;
          } else if (state.shader === "Depth") {
            const d = clamp01((item.avgZ + 1.5) / 3.0);
            const r = Math.round(d * 215);
            const g = Math.round(d * 234);
            const b = Math.round(d * 255);
            fill = `rgb(${r}, ${g}, ${b})`;
          } else {
            const diff = Math.max(0, item.rn[0] * lx + item.rn[1] * ly + item.rn[2] * lz);
            const spec = Math.pow(Math.max(0, item.rn[2]), 10) * 0.45;
            const r = Math.round(clamp01(0.10 + diff * 0.25 + spec) * 255);
            const g = Math.round(clamp01(0.24 + diff * 0.48 + spec) * 255);
            const b = Math.round(clamp01(0.50 + diff * 0.48 + spec) * 255);
            fill = `rgb(${r}, ${g}, ${b})`;
          }
          ctx.fillStyle = fill;
          ctx.fill();
          ctx.strokeStyle = "rgba(255,255,255,0.16)";
          ctx.lineWidth = 1;
          ctx.stroke();
        }
      }
    },
    dispose() {},
  };
}

export function mountWglViewport(container, initialSlice = {}) {
  let state = normalizeSlice(initialSlice);
  container.style.position = container.style.position || "relative";
  container.style.overflow = "hidden";
  container.innerHTML = "";

  const canvas = container.ownerDocument.createElement("canvas");
  canvas.style.width = "100%";
  canvas.style.height = "100%";
  canvas.style.display = "block";
  container.appendChild(canvas);

  const hud = container.ownerDocument.createElement("div");
  hud.style.cssText =
    "position:absolute;left:10px;bottom:10px;padding:4px 8px;border-radius:6px;" +
    "background:rgba(15,23,42,0.72);color:#E2E8F0;font:11px/1.3 system-ui,-apple-system,sans-serif;" +
    "border:1px solid rgba(148,163,184,0.28);pointer-events:none;letter-spacing:0.01em;";
  container.appendChild(hud);

  const renderer = setupWebGL(canvas) || setupCanvas2D(canvas);
  const updateHud = () => {
    const mode = renderer ? renderer.backend : "None";
    hud.textContent = `${mode} · ${state.shader}${state.wireframe ? " · Wireframe" : ""} · ${state.speed}%`;
  };
  updateHud();

  let rafId = null;
  let lastTs = 0;
  let rx = 0.45;
  let ry = 0.72;
  let disposed = false;

  const resize = () => {
    const rect = container.getBoundingClientRect();
    const dpr = Math.min(2, globalThis.devicePixelRatio || 1);
    const w = Math.max(1, Math.round((rect.width || 320) * dpr));
    const h = Math.max(1, Math.round((rect.height || 180) * dpr));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }
  };
  resize();

  const ro = typeof ResizeObserver === "function" ? new ResizeObserver(resize) : null;
  ro?.observe(container);

  const frame = (ts) => {
    if (disposed) return;
    if (!lastTs) lastTs = ts;
    const dt = Math.min(0.05, Math.max(0, (ts - lastTs) / 1000));
    lastTs = ts;

    const omega = (state.speed / 100) * 2.2;
    ry += omega * dt;
    rx += omega * 0.62 * dt;

    if (renderer) {
      renderer.render(canvas.width, canvas.height, rx, ry, state);
    }
    rafId = globalThis.requestAnimationFrame?.(frame) ?? null;
  };
  rafId = globalThis.requestAnimationFrame?.(frame) ?? null;

  return {
    update(nextSlice) {
      state = normalizeSlice(nextSlice);
      updateHud();
    },
    dispose() {
      disposed = true;
      if (rafId != null && typeof globalThis.cancelAnimationFrame === "function") {
        globalThis.cancelAnimationFrame(rafId);
        rafId = null;
      }
      ro?.disconnect();
      renderer?.dispose();
    },
  };
}
