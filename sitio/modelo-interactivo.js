(() => {
  const svg = document.getElementById('model-diagram');
  const canvas = document.getElementById('model-canvas');
  const detail = document.getElementById('model-detail');
  const error = document.getElementById('model-error');
  const model = window.MODELO_DBML;
  if (!model || !Array.isArray(model.tables) || !Array.isArray(model.refs)) {
    error.hidden = false;
    error.textContent = 'No se pudieron cargar los datos del modelo. Regenera la página desde el archivo DBML.';
    return;
  }

  const ns = 'http://www.w3.org/2000/svg';
  const width = 1170;
  const height = 530;
  const nodeWidth = 210;
  const nodeHeight = 90;
  const positions = {
    DIM_PACIENTE: [25, 30], DIM_CONVENIO: [25, 205], DIM_SERVICIO: [25, 380],
    FACT_ATENCIONES: [310, 205], DIM_FECHA: [620, 105], DIM_HORA: [620, 380],
    FACT_FEL_DETALLE: [930, 105], sysdiagrams: [930, 380]
  };
  const layout = new Map(model.tables.map((table, index) => [
    table.name, positions[table.name] || [25 + (index % 4) * 285, 30 + Math.floor(index / 4) * 175]
  ]));
  const create = (tag, attrs = {}) => {
    const element = document.createElementNS(ns, tag);
    for (const [key, value] of Object.entries(attrs)) element.setAttribute(key, value);
    return element;
  };
  const appendText = (parent, tag, text, attrs) => {
    const element = create(tag, attrs);
    element.textContent = text;
    parent.append(element);
    return element;
  };
  let scale = 1;
  let x = 0;
  let y = 0;
  let selected = null;
  let drag = null;

  function view() {
    svg.setAttribute('viewBox', `${x} ${y} ${width / scale} ${height / scale}`);
    document.getElementById('zoom-level').textContent = `${Math.round(scale * 100)} %`;
  }

  function zoom(next) {
    const previousWidth = width / scale;
    const previousHeight = height / scale;
    scale = Math.max(1, Math.min(3, next));
    x += (previousWidth - width / scale) / 2;
    y += (previousHeight - height / scale) / 2;
    view();
  }

  function showTable(table) {
    selected = table.name;
    for (const node of svg.querySelectorAll('.model-node')) {
      node.classList.toggle('selected', node.dataset.table === selected);
    }
    for (const edge of svg.querySelectorAll('.model-edge')) {
      edge.classList.toggle('selected', edge.dataset.from === selected || edge.dataset.to === selected);
    }
    detail.replaceChildren();
    const heading = document.createElement('h2');
    heading.textContent = table.name;
    detail.append(heading);
    const count = document.createElement('p');
    count.textContent = `${table.columns.length} campos en el diseño DBML`;
    detail.append(count);
    const list = document.createElement('dl');
    list.className = 'model-fields';
    for (const column of table.columns) {
      const term = document.createElement('dt');
      term.textContent = column.name + (column.primaryKey ? ' · PK' : '');
      const description = document.createElement('dd');
      description.textContent = column.type + (column.notNull ? ' · NOT NULL' : '') + (column.note ? ` — ${column.note}` : '');
      list.append(term, description);
    }
    detail.append(list);
    const relations = model.refs.filter(ref => ref.fromTable === selected || ref.toTable === selected);
    const title = document.createElement('h3');
    title.textContent = 'Relaciones';
    detail.append(title);
    if (!relations.length) {
      const empty = document.createElement('p');
      empty.textContent = 'Sin relaciones en el DBML.';
      detail.append(empty);
    } else {
      const listRelations = document.createElement('ul');
      for (const ref of relations) {
        const item = document.createElement('li');
        item.textContent = `${ref.fromTable}.${ref.fromColumn} → ${ref.toTable}.${ref.toColumn}`;
        listRelations.append(item);
      }
      detail.append(listRelations);
    }
  }

  for (const [index, ref] of model.refs.entries()) {
    const from = layout.get(ref.fromTable);
    const to = layout.get(ref.toTable);
    if (!from || !to) {
      error.hidden = false;
      error.textContent = 'El diagrama contiene una relación con una tabla inexistente. Regenera los datos del DBML.';
      return;
    }
    const right = to[0] > from[0];
    const x1 = from[0] + (right ? nodeWidth : 0);
    const x2 = to[0] + (right ? 0 : nodeWidth);
    const offset = (index % 3 - 1) * 8;
    const y1 = from[1] + nodeHeight / 2 + offset;
    const y2 = to[1] + nodeHeight / 2 + offset;
    const edge = create('path', {
      d: `M ${x1} ${y1} C ${(x1 + x2) / 2} ${y1}, ${(x1 + x2) / 2} ${y2}, ${x2} ${y2}`,
      class: 'model-edge', 'data-from': ref.fromTable, 'data-to': ref.toTable
    });
    appendText(edge, 'title', `${ref.fromTable}.${ref.fromColumn} → ${ref.toTable}.${ref.toColumn}`);
    svg.append(edge);
  }

  for (const table of model.tables) {
    const [left, top] = layout.get(table.name);
    const node = create('g', {
      class: 'model-node', transform: `translate(${left} ${top})`,
      tabindex: '0', role: 'button', 'aria-label': `Ver campos y relaciones de ${table.name}`,
      'data-table': table.name
    });
    node.append(create('rect', { width: nodeWidth, height: nodeHeight, rx: 10 }));
    appendText(node, 'text', table.name, { x: 14, y: 29, class: 'model-node-title' });
    appendText(node, 'text', `${table.columns.length} campos`, { x: 14, y: 52, class: 'model-node-subtitle' });
    appendText(node, 'text', table.name === 'sysdiagrams' ? 'Metadatos de SQL Server' : 'Seleccionar para explorar →', { x: 14, y: 72, class: 'model-node-subtitle' });
    node.addEventListener('click', () => showTable(table));
    node.addEventListener('keydown', event => {
      if (event.key === 'Enter' || event.key === ' ') {
        event.preventDefault();
        showTable(table);
      }
    });
    svg.append(node);
  }

  document.getElementById('zoom-in').addEventListener('click', () => zoom(scale * 1.25));
  document.getElementById('zoom-out').addEventListener('click', () => zoom(scale / 1.25));
  document.getElementById('zoom-reset').addEventListener('click', () => {
    scale = 1; x = 0; y = 0; view();
  });
  canvas.addEventListener('pointerdown', event => {
    if (event.button !== 0 || event.target.closest('.model-node')) return;
    drag = { startX: event.clientX, startY: event.clientY, x, y };
    canvas.setPointerCapture(event.pointerId);
    canvas.classList.add('dragging');
  });
  canvas.addEventListener('pointermove', event => {
    if (!drag) return;
    const rect = svg.getBoundingClientRect();
    x = drag.x - (event.clientX - drag.startX) * (width / scale) / rect.width;
    y = drag.y - (event.clientY - drag.startY) * (height / scale) / rect.height;
    view();
  });
  function endDrag() { drag = null; canvas.classList.remove('dragging'); }
  canvas.addEventListener('pointerup', endDrag);
  canvas.addEventListener('pointercancel', endDrag);
  view();
  const initial = model.tables.find(table => table.name === 'FACT_ATENCIONES');
  if (initial) showTable(initial);
})();
