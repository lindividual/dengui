import { mountSemantic } from './deng-semantic.js';
import { evaluateHostBindings } from './deng-composition.js';

const lit = (text) => ({ kind: 'literal', text });
const act = (event_json) => ({
  event_json,
  open_sheet: null,
  dismiss_sheet: false,
  confirm: null,
});

const baseNode = (kind, extra = {}) => ({
  kind,
  slot: -1,
  children: [],
  gap: 0,
  run_gap: 0,
  align: 'stretch',
  axis: '',
  below: 0,
  weight: 0,
  ...extra,
});

// ---------------------------------------------------------------------------
// Real WebGL Fragment Shader renderer for Phase D `UiModifier::Effect`
// ---------------------------------------------------------------------------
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

function mountWebGLShader(info, el) {
  const canvas = document.createElement('canvas');
  canvas.className = 'du-shader-canvas';
  el.prepend(canvas);

  const gl = canvas.getContext('webgl', { alpha: true, antialias: true });
  if (!gl) {
    canvas.remove();
    return null;
  }

  const compile = (type, src) => {
    const sh = gl.createShader(type);
    gl.shaderSource(sh, src);
    gl.compileShader(sh);
    return sh;
  };

  const prog = gl.createProgram();
  const vs = compile(gl.VERTEX_SHADER, VERT_SRC);
  const fs = compile(gl.FRAGMENT_SHADER, info.id === 'prism_grid' ? FRAG_PRISM : FRAG_AURORA);
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.useProgram(prog);

  const buf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  const posLoc = gl.getAttribLocation(prog, 'a_pos');
  gl.enableVertexAttribArray(posLoc);
  gl.vertexAttribPointer(posLoc, 2, gl.FLOAT, false, 0, 0);

  const locTime = gl.getUniformLocation(prog, 'u_time');
  const locBlur = gl.getUniformLocation(prog, 'u_blur');
  const locIntensity = gl.getUniformLocation(prog, 'u_intensity');
  const locCenter = gl.getUniformLocation(prog, 'u_center');
  const locRes = gl.getUniformLocation(prog, 'u_res');

  const uniformMap = Object.fromEntries(info.uniforms.map((u) => [u.name, u]));
  const state = {
    blur: uniformMap.u_blur?.value ?? 6.0,
    intensity: uniformMap.u_intensity?.value ?? 0.65,
    cx: uniformMap.u_center?.x ?? 0.5,
    cy: uniformMap.u_center?.y ?? 0.5,
    bindings: info.bindings ?? [],
  };

  const onMove = (e) => {
    const rect = el.getBoundingClientRect();
    if (rect.width > 0 && rect.height > 0) {
      state.cx = (e.clientX - rect.left) / rect.width;
      state.cy = 1.0 - (e.clientY - rect.top) / rect.height;
    }
  };
  el.addEventListener('pointermove', onMove);

  const applyCanvasBlur = () => {
    const blurPx = Math.max(0, (state.blur - 2.0) * 0.45);
    canvas.style.filter = blurPx > 0.1 ? `blur(${blurPx.toFixed(1)}px)` : '';
  };
  applyCanvasBlur();

  let rafId = 0;
  const start = performance.now();
  const renderFrame = (now) => {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(1, Math.round(el.clientWidth * dpr));
    const h = Math.max(1, Math.round(el.clientHeight * dpr));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
      gl.viewport(0, 0, w, h);
    }
    gl.useProgram(prog);
    gl.uniform1f(locTime, (now - start) / 1000);
    gl.uniform1f(locBlur, state.blur);
    gl.uniform1f(locIntensity, state.intensity);
    gl.uniform2f(locCenter, state.cx, state.cy);
    gl.uniform2f(locRes, w, h);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    rafId = requestAnimationFrame(renderFrame);
  };
  rafId = requestAnimationFrame(renderFrame);

  return {
    updateVars(_vars, evaluated) {
      if (evaluated?.uniforms?.u_blur != null) {
        state.blur = evaluated.uniforms.u_blur;
        applyCanvasBlur();
      }
      if (evaluated?.uniforms?.u_intensity != null) {
        state.intensity = evaluated.uniforms.u_intensity;
      }
    },
    destroy() {
      cancelAnimationFrame(rafId);
      el.removeEventListener('pointermove', onMove);
      canvas.remove();
    },
  };
}

// ---------------------------------------------------------------------------
// Demo App State (pure functional UiScreen builder)
// ---------------------------------------------------------------------------
const appState = {
  shaderId: 'liquid_aurora',
  webglEnabled: true,
  heroTaps: 0,
  todoTasks: [
    { id: 'task_shader', title: '真机验证 Metal / AGSL Shader', payload: 'task_shader' },
    { id: 'task_scroll', title: '测试 120Hz 滚动视差绑定', payload: 'task_scroll' },
  ],
  doneTasks: [
    { id: 'task_dgw2', title: 'DGW2 二进制编解码全绿', payload: 'task_dgw2' },
  ],
  priorityQueue: [
    { id: 'prio_nav', title: '1. 原生 NavigationStack 侧滑返回', subtitle: 'SwiftUI NavigationStack + Android PredictiveBackHandler' },
    { id: 'prio_shared', title: '2. 跨子树 matched_id 共享元素', subtitle: 'SwiftUI @Namespace + Compose SharedTransitionLayout + Web View Transitions' },
    { id: 'prio_hostvar', title: '3. 120Hz 零 FFI HostVar 实时绑定', subtitle: 'scroll / geometry / clock / focused 直接驱动属性与 uniform' },
    { id: 'prio_shader', title: '4. 内置 Metal / AGSL GPU Shader', subtitle: 'liquid_aurora / prism_grid 原生着色器预设' },
    { id: 'prio_reorder', title: '5. 列表项上下拖拽排序体验', subtitle: '按住右侧 ⋮⋮ 手柄上下拖动，体验悬浮卡片与实时让位动效' },
  ],
  sheetPlacement: null, // null | 'sheet' | 'fullscreen'
  popoverOpen: false,
  navStackDepth: 0,
};

const HERO_HOST_BINDINGS = [
  {
    source: { kind: 'interaction', id: 'hero', channel: 'hovered' },
    expr: { kind: 'interpolate', stops: [[0, 1.0], [1, 1.03]] },
    target: 'scale',
  },
  {
    source: { kind: 'scroll', id: 'demo', channel: 'offset_y' },
    expr: { kind: 'clamp', scale: -0.15, offset: 0, min: -24, max: 0 },
    target: 'offset_y',
  },
];

const HERO_EFFECT_BINDINGS = [
  {
    source: { kind: 'scroll', id: 'demo', channel: 'progress' },
    expr: { kind: 'interpolate', stops: [[0, 2], [1, 18]] },
    target: 'uniform:u_blur',
  },
  {
    source: { kind: 'interaction', id: 'hero', channel: 'hovered' },
    expr: { kind: 'spring', scale: 0.45, offset: 0.55, stiffness: 260, damping: 24 },
    target: 'uniform:u_intensity',
  },
];

function makeRow(id, title, subtitle = null, action = null) {
  return {
    kind: 'row',
    id,
    title: lit(title),
    subtitle: subtitle ? lit(subtitle) : null,
    value: null,
    icon: null,
    tone: 'default',
    accessory: { kind: 'none' },
    disabled: false,
    action,
    actions: [],
  };
}

function makeButton(id, label, event_json, role = 'secondary') {
  return {
    kind: 'button',
    button: {
      id,
      label: lit(label),
      icon: null,
      role,
      disabled: false,
      action: act(event_json),
    },
  };
}

function buildScreen() {
  const heroItems = [
    makeRow('hero_title', `GPU Shader: ${appState.shaderId}`, `点击卡片计数：${appState.heroTaps}（移动鼠标控制 u_center，拖动右侧滑块模拟 HostVar）`),
  ];

  const cardItems = [
    makeRow('card_hover', 'Hover Spring', 'interaction:card_a:hovered → scale 1.0 → 1.05'),
    makeRow('card_press', 'Press Clamp', 'interaction:card_b:pressed → scale 1.0 → 0.94'),
    makeRow('card_tilt', 'Hover Tilt', 'interaction:card_c:hovered → rotation 0° → -2.5°'),
  ];

  const kanbanItems = [];
  const makeTaskNodes = (tasks, colTag) => tasks.map((t) => {
    const slot = kanbanItems.length;
    kanbanItems.push(makeRow(t.id, t.title, `拖拽到另一列 · 或右键打开菜单 (${colTag})`));
    return baseNode('item', {
      slot,
      modifiers: [
        { kind: 'padding', top: 10, trailing: 12, bottom: 10, leading: 12 },
        { kind: 'background', paint: { light: 0xffffff, dark: 0x1e2433, opacity: 100 } },
        { kind: 'border', paint: { light: 0xdbe2ea, dark: 0x334155, opacity: 100 }, width: 1, radius: 10 },
        { kind: 'clip_rounded', radius: 10 },
        { kind: 'draggable', id: `drag_${t.id}`, drag_type: 'task', payload: t.payload },
        {
          kind: 'context_menu',
          actions: [
            { id: `move_${t.id}`, label: lit('切换列'), icon: null, role: 'secondary', disabled: false, action: act({ event: 'ToggleTask', payload: t.payload }) },
            { id: `del_${t.id}`, label: lit('删除任务'), icon: null, role: 'destructive', disabled: false, action: act({ event: 'DeleteTask', payload: t.payload }) },
          ],
        },
        {
          kind: 'host_bind',
          bindings: [
            {
              source: { kind: 'interaction', id: t.id, channel: 'hovered' },
              expr: { kind: 'interpolate', stops: [[0, 1], [1, 1.02]] },
              target: 'scale',
            },
          ],
        },
      ],
    });
  });

  const todoHeaderSlot = kanbanItems.length;
  kanbanItems.push(makeRow('hdr_todo', `待办 (${appState.todoTasks.length})`, 'drop_target · accepts ["task"]'));
  const todoNodes = makeTaskNodes(appState.todoTasks, 'Todo');
  const doneHeaderSlot = kanbanItems.length;
  kanbanItems.push(makeRow('hdr_done', `已完成 (${appState.doneTasks.length})`, 'drop_target · accepts ["task"]'));
  const doneNodes = makeTaskNodes(appState.doneTasks, 'Done');

  const overlayItems = [
    makeButton('btn_sheet', '打开 Sheet', { event: 'OpenSheet', placement: 'modal' }),
    makeButton('btn_fullscreen', '打开 Fullscreen', { event: 'OpenSheet', placement: 'fullscreen' }),
    makeButton('btn_popover', '打开 Popover', { event: 'OpenPopover' }),
    makeButton('btn_nav_push', 'Push 导航页', { event: 'NavPush' }),
  ];

  const screen = {
    id: 'v2_studio',
    title: lit('dengui v2.0 Studio'),
    title_mode: 'large',
    sections: [
      {
        id: 'shader_hero',
        header: lit('Phase D · Effect + HostVar Shader Hero'),
        footer: null,
        items: heroItems,
        composition: baseNode('column', {
          gap: 8,
          children: [
            baseNode('item', {
              slot: 0,
              modifiers: [
                { kind: 'padding', top: 28, trailing: 24, bottom: 28, leading: 24 },
              ],
            }),
          ],
          modifiers: [
            { kind: 'clip_rounded', radius: 18 },
            { kind: 'shadow', elevation: 2 },
            { kind: 'on_tap', id: 'hero_card', action: act({ event: 'TapHero' }) },
            {
              kind: 'host_bind',
              bindings: HERO_HOST_BINDINGS,
            },
            {
              kind: 'effect',
              id: appState.shaderId,
              uniforms: [
                { name: 'u_blur', kind: 'float', value: 5.0 },
                { name: 'u_intensity', kind: 'float', value: 0.7 },
                { name: 'u_center', kind: 'vec2', x: 0.5, y: 0.5 },
                { name: 'u_tint', kind: 'color', paint: { light: 0x3b82f6, dark: 0x60a5fa, opacity: 60 } },
              ],
              bindings: HERO_EFFECT_BINDINGS,
            },
          ],
        }),
      },
      {
        id: 'host_bind_cards',
        header: lit('Phase D · 零脚本 HostVar 交互卡片（悬停 / 按压实时驱动）'),
        footer: null,
        items: cardItems,
        composition: baseNode('row', {
          gap: 12,
          below: 640,
          children: [
            baseNode('item', {
              slot: 0,
              weight: 1,
              modifiers: [
                { kind: 'padding', top: 14, trailing: 14, bottom: 14, leading: 14 },
                { kind: 'background', paint: { light: 0xffffff, dark: 0x161b26, opacity: 100 } },
                { kind: 'border', paint: { light: 0xe2e8f0, dark: 0x2d3748, opacity: 100 }, width: 1, radius: 14 },
                { kind: 'clip_rounded', radius: 14 },
                { kind: 'animate', curve: 'spring', stiffness: 320, damping: 26 },
                {
                  kind: 'host_bind',
                  bindings: [
                    {
                      source: { kind: 'interaction', id: 'card_a', channel: 'hovered' },
                      expr: { kind: 'interpolate', stops: [[0, 1.0], [1, 1.05]] },
                      target: 'scale',
                    },
                  ],
                },
              ],
            }),
            baseNode('item', {
              slot: 1,
              weight: 1,
              modifiers: [
                { kind: 'padding', top: 14, trailing: 14, bottom: 14, leading: 14 },
                { kind: 'background', paint: { light: 0xffffff, dark: 0x161b26, opacity: 100 } },
                { kind: 'border', paint: { light: 0xe2e8f0, dark: 0x2d3748, opacity: 100 }, width: 1, radius: 14 },
                { kind: 'clip_rounded', radius: 14 },
                { kind: 'animate', curve: 'ease_out', ms: 160 },
                {
                  kind: 'host_bind',
                  bindings: [
                    {
                      source: { kind: 'interaction', id: 'card_b', channel: 'pressed' },
                      expr: { kind: 'clamp', scale: -0.06, offset: 1.0, min: 0.92, max: 1.0 },
                      target: 'scale',
                    },
                  ],
                },
              ],
            }),
            baseNode('item', {
              slot: 2,
              weight: 1,
              modifiers: [
                { kind: 'padding', top: 14, trailing: 14, bottom: 14, leading: 14 },
                { kind: 'background', paint: { light: 0xffffff, dark: 0x161b26, opacity: 100 } },
                { kind: 'border', paint: { light: 0xe2e8f0, dark: 0x2d3748, opacity: 100 }, width: 1, radius: 14 },
                { kind: 'clip_rounded', radius: 14 },
                { kind: 'animate', curve: 'ease_out', ms: 180 },
                {
                  kind: 'host_bind',
                  bindings: [
                    {
                      source: { kind: 'interaction', id: 'card_c', channel: 'hovered' },
                      expr: { kind: 'interpolate', stops: [[0, 0], [1, -2.5]] },
                      target: 'rotation',
                    },
                  ],
                },
              ],
            }),
          ],
        }),
      },
      {
        id: 'kanban',
        header: lit('Phase B / C-1 · 拖拽看板 + 右键 Context Menu'),
        footer: null,
        items: kanbanItems,
        composition: baseNode('row', {
          gap: 14,
          below: 640,
          children: [
            baseNode('column', {
              weight: 1,
              gap: 8,
              children: [baseNode('item', { slot: todoHeaderSlot }), ...todoNodes],
              modifiers: [
                { kind: 'padding', top: 12, trailing: 12, bottom: 12, leading: 12 },
                { kind: 'background', paint: { light: 0xf1f5f9, dark: 0x111520, opacity: 100 } },
                { kind: 'clip_rounded', radius: 14 },
                { kind: 'drop_target', id: 'col_todo', accepts: ['task'] },
              ],
            }),
            baseNode('column', {
              weight: 1,
              gap: 8,
              children: [baseNode('item', { slot: doneHeaderSlot }), ...doneNodes],
              modifiers: [
                { kind: 'padding', top: 12, trailing: 12, bottom: 12, leading: 12 },
                { kind: 'background', paint: { light: 0xf1f5f9, dark: 0x111520, opacity: 100 } },
                { kind: 'clip_rounded', radius: 14 },
                { kind: 'drop_target', id: 'col_done', accepts: ['task'] },
              ],
            }),
          ],
        }),
      },
      {
        id: 'priority_queue',
        header: lit('可拖拽排序列表 · 按住右侧 ⋮⋮ 上下拖动（支持 Alt+↑/↓）'),
        footer: lit('指针驱动实时位移：悬浮卡片 + 兄弟节点平滑让位 + 释放即时提交新顺序'),
        reorderable: true,
        items: appState.priorityQueue.map((p, idx) => ({
          ...makeRow(p.id, p.title, p.subtitle),
          value: lit(`#${idx + 1}`),
        })),
      },
      {
        id: 'overlays',
        header: lit('Phase C-2 · Sheet / Popover / NavigationStack 顶层浮层独占'),
        footer: null,
        items: overlayItems,
      },
    ],
    sheets: [
      {
        id: 'demo_sheet',
        title: lit(appState.sheetPlacement === 'fullscreen' ? 'Fullscreen Modal' : 'Sheet Inspector'),
        sections: [
          {
            id: 'sheet_body',
            header: lit('顶层交互保护已激活'),
            footer: null,
            items: [
              makeRow('sheet_info', 'Sheet 处于最顶层', '此时底层 Popover 与 NavigationStack 不会响应命令'),
              makeButton('sheet_close', '关闭 Sheet', { event: 'CloseSheet' }),
            ],
          },
        ],
      },
    ],
  };

  if (appState.sheetPlacement) {
    screen.presentation = {
      id: 'demo_sheet',
      placement: appState.sheetPlacement,
      on_dismiss: { event: 'CloseSheet' },
    };
  }
  if (appState.popoverOpen) {
    screen.popover = {
      id: 'demo_popover',
      anchor_id: 'btn_popover',
      edge: 'bottom',
      sections: [
        {
          id: 'pop_sec',
          header: lit('Anchored Popover'),
          footer: null,
          items: [
            makeRow('pop_item', 'Popover 面板', '点击外部遮罩或下方按钮关闭'),
            makeButton('pop_close', '关闭 Popover', { event: 'ClosePopover' }),
          ],
        },
      ],
      on_dismiss: act({ event: 'ClosePopover' }),
    };
  }
  if (appState.navStackDepth > 0) {
    const entries = [{ id: 'root', title: lit('Studio Home'), sections: [] }];
    for (let i = 1; i <= appState.navStackDepth; i++) {
      entries.push({
        id: `detail_${i}`,
        title: lit(`Navigation Level ${i}`),
        sections: [
          {
            id: `nav_sec_${i}`,
            header: lit(`栈深度 ${i}`),
            footer: null,
            items: [
              makeRow(`nav_info_${i}`, `详情页 #${i}`, '点击左上角返回或继续 Push'),
              makeButton(`nav_push_${i}`, '再 Push 一层', { event: 'NavPush' }),
            ],
          },
        ],
      });
    }
    screen.nav_stack = {
      entries,
      on_pop: act({ event: 'NavPop' }),
    };
  }
  return screen;
}

// ---------------------------------------------------------------------------
// Mount Real dengui Web Host + Inspector Panel
// ---------------------------------------------------------------------------
let subscriber = null;
const eventHistory = [];

function logEvent(ev) {
  eventHistory.unshift(`${new Date().toLocaleTimeString()}  ${JSON.stringify(ev)}`);
  if (eventHistory.length > 20) eventHistory.pop();
  document.querySelector('#event-log').textContent = eventHistory.join('\n');
}

function moveTask(payload, targetCol) {
  const all = [...appState.todoTasks, ...appState.doneTasks];
  const task = all.find((t) => t.payload === payload);
  if (!task) return;
  appState.todoTasks = appState.todoTasks.filter((t) => t.payload !== payload);
  appState.doneTasks = appState.doneTasks.filter((t) => t.payload !== payload);
  if (targetCol === 'col_done') appState.doneTasks.push(task);
  else appState.todoTasks.push(task);
}

const core = {
  subscribeSlice(_key, cb) {
    subscriber = cb;
    return () => { subscriber = null; };
  },
  dispatch(ev) {
    logEvent(ev);
    if (ev?.event === 'TapHero') {
      appState.heroTaps += 1;
    } else if (ev?.event === 'OpenSheet') {
      appState.sheetPlacement = ev.placement || 'modal';
    } else if (ev?.event === 'CloseSheet') {
      appState.sheetPlacement = null;
    } else if (ev?.event === 'OpenPopover') {
      appState.popoverOpen = true;
    } else if (ev?.event === 'ClosePopover') {
      appState.popoverOpen = false;
    } else if (ev?.event === 'NavPush') {
      appState.navStackDepth += 1;
    } else if (ev?.event === 'NavPop') {
      appState.navStackDepth = Math.max(0, appState.navStackDepth - 1);
    } else if (ev?.event === 'ToggleTask') {
      const inTodo = appState.todoTasks.some((t) => t.payload === ev.payload);
      moveTask(ev.payload, inTodo ? 'col_done' : 'col_todo');
    } else if (ev?.event === 'DeleteTask') {
      appState.todoTasks = appState.todoTasks.filter((t) => t.payload !== ev.payload);
      appState.doneTasks = appState.doneTasks.filter((t) => t.payload !== ev.payload);
    } else if (ev?.$dengui_input?.kind === 'drop') {
      moveTask(ev.$dengui_input.value?.payload, ev.$dengui_input.id);
    } else if (ev?.$dengui_input?.id === 'priority_queue' && Array.isArray(ev.$dengui_input.value)) {
      const byId = new Map(appState.priorityQueue.map((item) => [item.id, item]));
      const reordered = ev.$dengui_input.value.map((id) => byId.get(id)).filter(Boolean);
      if (reordered.length === appState.priorityQueue.length) {
        appState.priorityQueue = reordered;
      }
    }
    present();
  },
};

const appRoot = document.querySelector('#app');
let host = null;

function mountHost() {
  host?.destroy();
  host = mountSemantic(appRoot, core, 'main', {
    renderShaderEffect: appState.webglEnabled ? mountWebGLShader : undefined,
    onError(err) {
      console.error(err);
      logEvent({ error: String(err?.message || err) });
    },
  });
  present();
}

function present() {
  subscriber?.(buildScreen());
  refreshInspect();
  runSimulation();
}

function refreshInspect() {
  if (!host) return;
  const info = host.inspect();
  document.querySelector('#inspect-output').textContent = JSON.stringify(info, null, 2);
}

function runSimulation() {
  const progress = Number(document.querySelector('#sim-progress').value);
  const offsetY = Number(document.querySelector('#sim-offset').value);
  const hovered = Number(document.querySelector('#sim-hover').value);

  document.querySelector('#val-progress').textContent = progress.toFixed(2);
  document.querySelector('#val-offset').textContent = String(offsetY);
  document.querySelector('#val-hover').textContent = hovered.toFixed(2);

  const vars = {
    'scroll:demo:progress': progress,
    'scroll:demo:offset_y': offsetY,
    'interaction:hero:hovered': hovered,
  };
  host?.simulateHostVar(vars);
  const evaluated = evaluateHostBindings([...HERO_HOST_BINDINGS, ...HERO_EFFECT_BINDINGS], vars);
  document.querySelector('#sim-output').textContent = JSON.stringify({
    cmd: 'simulate_host_var',
    vars,
    evaluated,
  }, null, 2);
}

// Wire inspector controls + live stage scroll binding
document.querySelector('#toggle-webgl').addEventListener('change', (e) => {
  appState.webglEnabled = e.target.checked;
  mountHost();
});

document.querySelector('#btn-cycle-shader').addEventListener('click', () => {
  appState.shaderId = appState.shaderId === 'liquid_aurora' ? 'prism_grid' : 'liquid_aurora';
  present();
});

for (const id of ['#sim-progress', '#sim-offset', '#sim-hover']) {
  document.querySelector(id).addEventListener('input', runSimulation);
}

document.querySelector('#btn-refresh-inspect').addEventListener('click', refreshInspect);
document.querySelector('#btn-clear-log').addEventListener('click', () => {
  eventHistory.length = 0;
  document.querySelector('#event-log').textContent = '已清空';
});

const stageEl = document.querySelector('#stage');
stageEl.addEventListener('scroll', () => {
  const maxScroll = Math.max(1, stageEl.scrollHeight - stageEl.clientHeight);
  const p = Math.min(1, Math.max(0, stageEl.scrollTop / maxScroll));
  document.querySelector('#sim-progress').value = p.toFixed(2);
  document.querySelector('#sim-offset').value = String(Math.round(stageEl.scrollTop));
  runSimulation();
});

mountHost();
