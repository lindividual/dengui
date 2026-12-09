import * as bundle from './bundle.js';
import { createDengCore } from './deng-core.js';

const core = createDengCore(bundle);
window.__denguiDebug = (cmd) => core.debug(cmd);

const countsEl = document.getElementById('counts');
const clearBtn = document.getElementById('clear-completed');
const filtersEl = document.getElementById('filters');
const listEl = document.getElementById('list');
const formEl = document.getElementById('composer');
const inputEl = document.getElementById('draft-input');
const addBtn = document.getElementById('add-btn');
const toastEl = document.getElementById('toast');

let isComposing = false;

inputEl.addEventListener('compositionstart', () => {
  isComposing = true;
});

inputEl.addEventListener('compositionend', () => {
  isComposing = false;
  core.dispatch({ type: 'edit_draft', text: inputEl.value });
});

inputEl.addEventListener('input', () => {
  if (!isComposing) {
    core.dispatch({ type: 'edit_draft', text: inputEl.value });
  }
});

formEl.addEventListener('submit', (e) => {
  e.preventDefault();
  if (!isComposing) {
    core.dispatch({ type: 'add' });
  }
});

clearBtn.addEventListener('click', () => {
  core.dispatch({ type: 'clear_completed' });
});

function renderFilters(vm) {
  const filters = [
    ['all', `All (${vm.counts.all})`],
    ['active', `Active (${vm.counts.active})`],
    ['done', `Done (${vm.counts.done})`],
  ];
  filtersEl.replaceChildren(
    ...filters.map(([key, label]) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = vm.filter === key ? 'filter active' : 'filter';
      btn.textContent = label;
      btn.setAttribute('aria-pressed', String(vm.filter === key));
      btn.addEventListener('click', () =>
        core.dispatch({ type: 'set_filter', filter: key })
      );
      return btn;
    })
  );
}

function renderList(vm) {
  if (vm.items.length === 0) {
    const empty = document.createElement('div');
    empty.className = 'empty';
    empty.textContent = vm.empty_message;
    listEl.replaceChildren(empty);
    return;
  }
  const rows = vm.items.map((item) => {
    const row = document.createElement('div');
    row.className = item.done ? 'todo-row done' : 'todo-row';

    const checkbox = document.createElement('input');
    checkbox.type = 'checkbox';
    checkbox.checked = item.done;
    checkbox.setAttribute('aria-label', `Toggle ${item.title}`);
    checkbox.addEventListener('change', () =>
      core.dispatch({ type: 'toggle', id: item.id })
    );

    const title = document.createElement('span');
    title.className = 'todo-title';
    title.textContent = item.title;

    const del = document.createElement('button');
    del.type = 'button';
    del.className = 'delete-btn';
    del.textContent = 'Delete';
    del.addEventListener('click', () =>
      core.dispatch({ type: 'delete', id: item.id })
    );

    row.append(checkbox, title, del);
    return row;
  });
  listEl.replaceChildren(...rows);
}

function render(vm) {
  document.body.classList.toggle('compact', Boolean(vm.compact));
  countsEl.textContent = `${vm.counts.active} remaining · ${vm.counts.done} done`;
  clearBtn.hidden = !vm.can_clear_completed;

  if (!isComposing && inputEl.value !== vm.draft) {
    inputEl.value = vm.draft;
  }
  addBtn.disabled = !vm.can_add;

  renderFilters(vm);
  renderList(vm);

  if (vm.toast) {
    toastEl.textContent = vm.toast;
    toastEl.hidden = false;
  } else {
    toastEl.hidden = true;
  }
}

core.subscribe(render);
core.start();
core.bindBrowserEnvironment();
