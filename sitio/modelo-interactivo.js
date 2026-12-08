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
  const nodeWidth = 220;
  const nodeHeight = 100;
  const descriptions = {
    DIM_HORA: 'Atenciones por hora y franja',
    DIM_PACIENTE: 'Paciente de cada atención',
    DIM_SERVICIO: 'Tipo de servicio y sede',
    FACT_ATENCIONES: 'Una fila por atención',
    sysdiagrams: 'Metadatos técnicos de SQL Server',
    DIM_FECHA: 'Calendario de atención, alta y FEL',
    DIM_CONVENIO: 'Pagador y tipo de convenio',
    FACT_FEL_DETALLE: 'Líneas de facturación FEL'
  };
  const tableInfo = {
    DIM_HORA: {
      lineage: 'DW_HOSPITAL.dbo.usp_CargarDimHora genera las 24 horas. FACT_ATENCIONES busca la hora de HR_ATENDIMENTO mediante HORA_NUM.',
      evidence: 'Definición local revisada; el maestro de atenciones tuvo una ejecución correcta observada el 08/12/2026. La coincidencia entre el procedimiento local y el instalado no se verificó.'
    },
    DIM_PACIENTE: {
      lineage: 'Los campos CD_PACIENTE y NM_PACIENTE de DW_HOSPITAL_STAGING.stg.STG_ATENCIONES alimentan DIM_PACIENTE; FACT_ATENCIONES resuelve la SK por CD_PACIENTE.',
      evidence: 'Definición local revisada; el maestro de atenciones tuvo una ejecución correcta observada el 08/12/2026. La coincidencia entre el procedimiento local y el instalado no se verificó.'
    },
    DIM_SERVICIO: {
      lineage: 'Los campos CD_ORI_ATE y DS_ORI_ATE de STG_ATENCIONES alimentan DIM_SERVICIO; el cargador local deriva tipo, sede y categoría. FACT_ATENCIONES resuelve la SK por CD_ORI_ATE.',
      evidence: 'Definición local revisada; el maestro de atenciones tuvo una ejecución correcta observada el 08/12/2026. La coincidencia entre el procedimiento local y el instalado no se verificó.'
    },
    FACT_ATENCIONES: {
      lineage: 'Oracle DBAMV se extrae a RAW_ATENCIONES y se valida en STG_ATENCIONES; luego las dimensiones se usan para cargar FACT_ATENCIONES. La consulta Oracle documentada usa una ventana móvil de 30 días; el DW alimenta vistas pbi para Power BI.',
      evidence: 'La ejecución 165 del maestro y el lote 83 de staging aparecen correctos el 08/12/2026. No se documentó una conciliación final entre STG y la fact ni la actualización del servicio Power BI.'
    },
    DIM_FECHA: {
      lineage: 'DW_HOSPITAL.dbo.usp_CargarDimFecha genera el calendario; FACT_ATENCIONES usa la dimensión para fecha de atención y fecha de alta, y FACT_FEL_DETALLE para fecha DTE.',
      evidence: 'Definición local revisada; el maestro de atenciones tuvo una ejecución correcta observada el 08/12/2026. La coincidencia entre el procedimiento local y el instalado no se verificó.'
    },
    DIM_CONVENIO: {
      lineage: 'Los campos CD_CONVENIO y NM_CONVENIO de STG_ATENCIONES alimentan DIM_CONVENIO; el cargador local deriva tipo, indicadores y país. FACT_ATENCIONES resuelve la SK por CD_CONVENIO.',
      evidence: 'Definición local revisada; el maestro de atenciones tuvo una ejecución correcta observada el 08/12/2026. La coincidencia entre el procedimiento local y el instalado no se verificó.'
    },
    FACT_FEL_DETALLE: {
      lineage: 'FEL.dbo.Dte y DteDetalle se procesan con dbo.usp_Cargar_FACT_FEL_DETALLE para generar FACT_FEL_DETALLE; solo comparte DIM_FECHA en este diseño.',
      evidence: 'Se observaron dos lotes FACT_OK el 04/12/2026. No se confirmó que SSIS orqueste esta carga ni que la copia local coincida con el procedimiento instalado.'
    },
    sysdiagrams: {
      lineage: 'Metadatos internos de diagramas de SQL Server; no participa en el ETL ni en el modelo analítico.',
      evidence: 'Objeto técnico del DBML; se oculta por defecto y no representa una entidad de negocio.'
    }
  };
  const positions = {
    DIM_PACIENTE: [25, 30], DIM_CONVENIO: [25, 205], DIM_SERVICIO: [25, 380],
    FACT_ATENCIONES: [310, 205], DIM_FECHA: [620, 105], DIM_HORA: [620, 380],
    FACT_FEL_DETALLE: [930, 105], sysdiagrams: [930, 380]
  };
  const layout = new Map(model.tables.map((table, index) => [
    table.name, positions[table.name] || [25 + (index % 4) * 285, 30 + Math.floor(index / 4) * 175]
  ]));
  const initialLayout = new Map([...layout].map(([name, position]) => [name, [...position]]));
  const nodes = new Map();
  const edges = [];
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
  let nodeDrag = null;
  const search = document.getElementById('model-search');
  const filters = {
    dimension: document.getElementById('filter-dimensions'),
    fact: document.getElementById('filter-facts'),
    technical: document.getElementById('filter-technical')
  };
  const resultsCount = document.getElementById('model-results-count');

  function category(table) {
    if (table.name.startsWith('DIM_')) return 'dimension';
    if (table.name.startsWith('FACT_')) return 'fact';
    return 'technical';
  }

  function normalize(value) {
    return String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLocaleLowerCase('es');
  }

  function matchesSearch(table, query) {
    if (!query) return true;
    const info = tableInfo[table.name] || {};
    const fields = table.columns.flatMap(column => [column.name, column.type, column.note]);
    return normalize([table.name, descriptions[table.name], table.note, info.lineage, ...fields].join(' ')).includes(query);
  }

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
    const summary = document.createElement('p');
    summary.className = 'model-table-summary';
    summary.textContent = descriptions[table.name] || 'Tabla del modelo de datos hospitalario.';
    detail.append(summary);
    const info = tableInfo[table.name] || {};
    const facts = document.createElement('dl');
    facts.className = 'model-detail-facts';
    const addFact = (label, value) => {
      const wrapper = document.createElement('div');
      const term = document.createElement('dt');
      term.textContent = label;
      const description = document.createElement('dd');
      description.textContent = value;
      wrapper.append(term, description);
      facts.append(wrapper);
    };
    const primaryKeys = table.columns.filter(column => column.primaryKey).map(column => column.name);
    const foreignKeys = model.refs
      .filter(ref => ref.fromTable === selected)
      .map(ref => `${ref.fromColumn} referencia ${ref.toTable}.${ref.toColumn}`);
    addFact('Grano', table.note || 'No especificado en el DBML.');
    addFact('Clave primaria', primaryKeys.length ? primaryKeys.join(', ') : 'No declarada en el DBML.');
    addFact('Claves foráneas', foreignKeys.length ? foreignKeys.join('; ') : 'No declaradas en el DBML.');
    addFact('Linaje', info.lineage || 'No documentado para este objeto.');
    detail.append(facts);
    if (info.evidence) {
      const evidence = document.createElement('p');
      evidence.className = 'model-evidence';
      evidence.textContent = `Estado de evidencia: ${info.evidence}`;
      detail.append(evidence);
    }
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
        item.textContent = `${ref.fromTable}.${ref.fromColumn} se relaciona con ${ref.toTable}.${ref.toColumn}`;
        listRelations.append(item);
      }
      detail.append(listRelations);
    }
  }

  function clearSelection(message) {
    selected = null;
    for (const node of svg.querySelectorAll('.model-node')) node.classList.remove('selected');
    for (const edge of svg.querySelectorAll('.model-edge')) edge.classList.remove('selected');
    detail.replaceChildren();
    const heading = document.createElement('h2');
    heading.textContent = 'Explorar el modelo';
    const text = document.createElement('p');
    text.textContent = message;
    detail.append(heading, text);
  }

  function applyFilters() {
    const query = normalize(search.value.trim());
    const visibleTables = new Map();
    let visibleCount = 0;
    for (const table of model.tables) {
      const visible = filters[category(table)].checked && matchesSearch(table, query);
      visibleTables.set(table.name, visible);
      visibleCount += Number(visible);
      const node = nodes.get(table.name);
      node.setAttribute('display', visible ? '' : 'none');
      node.setAttribute('aria-hidden', String(!visible));
      node.setAttribute('tabindex', visible ? '0' : '-1');
    }
    for (const { element, ref } of edges) {
      const visible = visibleTables.get(ref.fromTable) && visibleTables.get(ref.toTable);
      element.setAttribute('display', visible ? '' : 'none');
    }
    resultsCount.textContent = `${visibleCount} de ${model.tables.length} objetos`;
    if (selected && !visibleTables.get(selected)) {
      clearSelection('La tabla seleccionada no coincide con la búsqueda o los filtros actuales.');
    } else if (!visibleCount) {
      clearSelection('No hay tablas o campos que coincidan. Prueba otro término o activa más tipos de objeto.');
    }
  }

  function updateEdges() {
    for (const { element, ref, index } of edges) {
      const from = layout.get(ref.fromTable);
      const to = layout.get(ref.toTable);
      const fromCenterX = from[0] + nodeWidth / 2;
      const fromCenterY = from[1] + nodeHeight / 2;
      const toCenterX = to[0] + nodeWidth / 2;
      const toCenterY = to[1] + nodeHeight / 2;
      const dx = toCenterX - fromCenterX;
      const dy = toCenterY - fromCenterY;
      const offset = (index % 3 - 1) * 8;
      if (Math.abs(dx) >= Math.abs(dy)) {
        const x1 = from[0] + (dx >= 0 ? nodeWidth : 0);
        const x2 = to[0] + (dx >= 0 ? 0 : nodeWidth);
        const y1 = fromCenterY + offset;
        const y2 = toCenterY + offset;
        const controlX = (x1 + x2) / 2;
        element.setAttribute('d', `M ${x1} ${y1} C ${controlX} ${y1}, ${controlX} ${y2}, ${x2} ${y2}`);
      } else {
        const y1 = from[1] + (dy >= 0 ? nodeHeight : 0);
        const y2 = to[1] + (dy >= 0 ? 0 : nodeHeight);
        const x1 = fromCenterX + offset;
        const x2 = toCenterX + offset;
        const controlY = (y1 + y2) / 2;
        element.setAttribute('d', `M ${x1} ${y1} C ${x1} ${controlY}, ${x2} ${controlY}, ${x2} ${y2}`);
      }
    }
  }

  function moveNode(tableName, nextX, nextY) {
    const position = layout.get(tableName);
    position[0] = Math.max(0, Math.min(width - nodeWidth, nextX));
    position[1] = Math.max(0, Math.min(height - nodeHeight, nextY));
    nodes.get(tableName).setAttribute('transform', `translate(${position[0]} ${position[1]})`);
    updateEdges();
  }

  for (const [index, ref] of model.refs.entries()) {
    if (!layout.has(ref.fromTable) || !layout.has(ref.toTable)) {
      error.hidden = false;
      error.textContent = 'El diagrama contiene una relación con una tabla inexistente. Regenera los datos del DBML.';
      return;
    }
    const edge = create('path', {
      class: 'model-edge', 'data-from': ref.fromTable, 'data-to': ref.toTable
    });
    appendText(edge, 'title', `${ref.fromTable}.${ref.fromColumn} se relaciona con ${ref.toTable}.${ref.toColumn}`);
    svg.append(edge);
    edges.push({ element: edge, ref, index });
  }

  for (const table of model.tables) {
    const [left, top] = layout.get(table.name);
    const node = create('g', {
      class: 'model-node', transform: `translate(${left} ${top})`,
      tabindex: '0', role: 'button',
      'aria-label': `Mover ${table.name} con arrastre o flechas; seleccionar para ver su descripción, campos y relaciones`,
      'data-table': table.name
    });
    node.append(create('rect', { width: nodeWidth, height: nodeHeight, rx: 10 }));
    appendText(node, 'text', table.name, { x: 14, y: 25, class: 'model-node-title' });
    appendText(node, 'text', `${table.columns.length} campos`, { x: 14, y: 45, class: 'model-node-subtitle' });
    const description = descriptions[table.name] || 'Tabla del modelo de datos hospitalario.';
    appendText(node, 'text', description, { x: 14, y: 66, class: 'model-node-description' });
    nodes.set(table.name, node);
    node.addEventListener('pointerdown', event => {
      if (event.button !== 0) return;
      event.stopPropagation();
      node.dataset.dragged = 'false';
      nodeDrag = {
        tableName: table.name,
        pointerId: event.pointerId,
        startX: event.clientX,
        startY: event.clientY,
        origin: [...layout.get(table.name)],
        moved: false
      };
      node.setPointerCapture(event.pointerId);
      node.classList.add('dragging');
    });
    node.addEventListener('pointermove', event => {
      if (!nodeDrag || nodeDrag.pointerId !== event.pointerId || nodeDrag.tableName !== table.name) return;
      const rect = svg.getBoundingClientRect();
      const deltaX = (event.clientX - nodeDrag.startX) * (width / scale) / rect.width;
      const deltaY = (event.clientY - nodeDrag.startY) * (height / scale) / rect.height;
      if (!nodeDrag.moved && Math.hypot(deltaX, deltaY) < 3) return;
      nodeDrag.moved = true;
      moveNode(table.name, nodeDrag.origin[0] + deltaX, nodeDrag.origin[1] + deltaY);
    });
    const finishNodeDrag = event => {
      if (!nodeDrag || nodeDrag.pointerId !== event.pointerId || nodeDrag.tableName !== table.name) return;
      node.dataset.dragged = String(nodeDrag.moved);
      if (nodeDrag.moved) {
        window.setTimeout(() => { node.dataset.dragged = 'false'; }, 0);
      }
      nodeDrag = null;
      node.classList.remove('dragging');
    };
    node.addEventListener('pointerup', finishNodeDrag);
    node.addEventListener('pointercancel', finishNodeDrag);
    node.addEventListener('click', () => {
      if (node.dataset.dragged === 'true') {
        node.dataset.dragged = 'false';
        return;
      }
      showTable(table);
    });
    node.addEventListener('keydown', event => {
      const steps = event.shiftKey ? 30 : 10;
      const position = layout.get(table.name);
      if (event.key === 'ArrowLeft' || event.key === 'ArrowRight' ||
          event.key === 'ArrowUp' || event.key === 'ArrowDown') {
        event.preventDefault();
        const deltaX = event.key === 'ArrowLeft' ? -steps : event.key === 'ArrowRight' ? steps : 0;
        const deltaY = event.key === 'ArrowUp' ? -steps : event.key === 'ArrowDown' ? steps : 0;
        moveNode(table.name, position[0] + deltaX, position[1] + deltaY);
      } else if (event.key === 'Enter' || event.key === ' ') {
        event.preventDefault();
        showTable(table);
      }
    });
    svg.append(node);
  }
  updateEdges();

  document.getElementById('zoom-in').addEventListener('click', () => zoom(scale * 1.25));
  document.getElementById('zoom-out').addEventListener('click', () => zoom(scale / 1.25));
  document.getElementById('zoom-reset').addEventListener('click', () => {
    scale = 1; x = 0; y = 0; view();
    for (const [tableName, position] of initialLayout) {
      moveNode(tableName, position[0], position[1]);
    }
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
  search.addEventListener('input', applyFilters);
  for (const filter of Object.values(filters)) filter.addEventListener('change', applyFilters);
  view();
  const initial = model.tables.find(table => table.name === 'FACT_ATENCIONES');
  if (initial) showTable(initial);
  applyFilters();
})();
