const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const sitio = __dirname;
const base = path.dirname(sitio);
const read = file => fs.readFileSync(path.join(base, file), 'utf8');

function parseDbml(text) {
  const tables = [];
  const refs = [];
  let table = null;
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    const start = /^Table\s+(\w+)\s*\{$/.exec(line);
    if (start) {
      if (table) throw new Error(`Tabla anidada: ${line}`);
      table = { name: start[1], columns: [], note: '' };
      tables.push(table);
      continue;
    }
    if (table && line === '}') {
      table = null;
      continue;
    }
    if (table) {
      if (line.startsWith('Note:')) {
        const note = /^Note:\s*'([^']*)'$/.exec(line);
        if (!note) throw new Error(`Nota DBML no reconocida: ${line}`);
        table.note = note[1];
        continue;
      }
      if (!line || line.startsWith('//')) continue;
      const column = /^(\w+)\s+(\w+(?:\([^)]*\))?)(?:\s+\[(.*)\])?$/.exec(line);
      if (!column) throw new Error(`Columna DBML no reconocida: ${line}`);
      const options = column[3] || '';
      const note = /(?:^|,\s*)note:\s*'([^']*)'/.exec(options);
      table.columns.push({
        name: column[1],
        type: column[2],
        primaryKey: /(?:^|,\s*)pk(?:,|$)/.test(options),
        notNull: /(?:^|,\s*)not null(?:,|$)/.test(options),
        note: note ? note[1] : ''
      });
      continue;
    }
    if (line.startsWith('Ref:')) {
      const ref = /^Ref:\s*(\w+)\.(\w+)\s*>\s*(\w+)\.(\w+)\s*(?:\/\/.*)?$/.exec(line);
      if (!ref) throw new Error(`Relación DBML no reconocida: ${line}`);
      refs.push({ fromTable: ref[1], fromColumn: ref[2], toTable: ref[3], toColumn: ref[4] });
    }
  }
  if (table || !tables.length) throw new Error('El DBML no contiene tablas completas.');
  const names = new Set();
  for (const item of tables) {
    if (names.has(item.name) || !item.columns.length) throw new Error(`Tabla duplicada o sin campos: ${item.name}`);
    names.add(item.name);
  }
  for (const ref of refs) {
    for (const [tableName, columnName] of [[ref.fromTable, ref.fromColumn], [ref.toTable, ref.toColumn]]) {
      const target = tables.find(item => item.name === tableName);
      if (!target || !target.columns.some(column => column.name === columnName)) {
        throw new Error(`Relación con campo inexistente: ${tableName}.${columnName}`);
      }
    }
  }
  return { tables, refs };
}

function documentHtml(file) {
  const result = spawnSync('pandoc', [
    '--from=markdown', '--to=html5', '--standalone', '--toc', '--toc-depth=2',
    '--syntax-highlighting=none', `--template=${path.join(sitio, 'plantilla-documento.html')}`,
    path.join(base, file)
  ], { encoding: 'utf8', maxBuffer: 10 * 1024 * 1024 });
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error(`Pandoc falló para ${file}: ${result.stderr}`);
  return result.stdout
    .replaceAll('href="README_PROYECTO_DW_SSIS_POWER_BI.md"', 'href="proyecto.html"')
    .replaceAll('href="README_FLUJO_ETL.md"', 'href="etl.html"')
    .replaceAll('href="README_GUIA_SSIS.md"', 'href="ssis.html"')
    .replaceAll('href="README_FACT_FEL_DETALLE.md"', 'href="fel.html"');
}

function page(template, title, content, scripts = '') {
  return template.replace('{{TITLE}}', title).replace('{{SCRIPTS}}', scripts).replace('{{CONTENT}}', content);
}

const files = Object.create(null);

function linkedFiles(content) {
  return content.replace(/href="([^"]+)"/g, (original, href) => {
    if (!/\.(?:sql|dtsx|dbml|dbdiagram|txt|pbip|md)$/i.test(href)) return original;
    if (!Object.hasOwn(files, href)) {
      const source = path.resolve(base, decodeURIComponent(href));
      if (!fs.existsSync(source)) {
        files[href] = {
          text: `Archivo no disponible en esta copia local.\n\nRuta esperada: ${decodeURIComponent(href)}`,
          highlighted: '', sql: false, available: false
        };
        return `href="visor.html?archivo=${encodeURIComponent(href)}"`;
      }
      const text = fs.readFileSync(source, 'utf8').replace(/^\uFEFF/, '');
      const sql = /\.sql$/i.test(href);
      let highlighted = '';
      if (sql) {
        const longest = Math.max(2, ...Array.from(text.matchAll(/`+/g), match => match[0].length));
        const fence = '`'.repeat(longest + 1);
        const result = spawnSync('pandoc', ['--from=markdown', '--to=html5'], {
          input: `${fence}sql\n${text}\n${fence}\n`,
          encoding: 'utf8', maxBuffer: 10 * 1024 * 1024
        });
        if (result.error) throw result.error;
        if (result.status !== 0) throw new Error(`Pandoc falló para ${href}: ${result.stderr}`);
        highlighted = result.stdout;
      }
      files[href] = { text: sql ? '' : text, highlighted, sql, available: true };
    }
    return `href="visor.html?archivo=${encodeURIComponent(href)}"`;
  });
}

const template = read(path.join('sitio', 'plantilla.html'));
const model = parseDbml(read('Diseno_Modelo_Estrella_Hospital_FEL.dbml'));
const pages = [
  ['inicio.html', 'Inicio', read(path.join('sitio', 'inicio.html'))],
  ['etl.html', 'Flujo ETL', documentHtml('README_FLUJO_ETL.md')],
  ['ssis.html', 'Guía práctica de SSIS', documentHtml('README_GUIA_SSIS.md')],
  ['modelo.html', 'Modelo estrella', read(path.join('sitio', 'modelo.html')), '<script defer src="sitio/modelo-datos.js"></script>\n  <script defer src="sitio/modelo-interactivo.js"></script>'],
  ['informes.html', 'Vistas Power BI', read(path.join('sitio', 'informes.html'))],
  ['proyecto.html', 'Guía del proyecto', documentHtml('README_PROYECTO_DW_SSIS_POWER_BI.md')],
  ['fel.html', 'Guía FEL', documentHtml('README_FACT_FEL_DETALLE.md')],
  ['visor.html', 'Visor de archivos', read(path.join('sitio', 'visor.html')), '<script defer src="sitio/archivos-datos.js"></script>\n  <script defer src="sitio/visor.js"></script>']
];

const rendered = pages.map(([file, title, content, scripts]) => [
  file, page(template, title, file === 'visor.html' ? content : linkedFiles(content), scripts)
]);
fs.writeFileSync(path.join(sitio, 'modelo-datos.js'), `window.MODELO_DBML = ${JSON.stringify(model, null, 2)};\n`, 'utf8');
fs.writeFileSync(path.join(sitio, 'archivos-datos.js'), `window.ARCHIVOS_DOCUMENTACION = ${JSON.stringify(files)};\n`, 'utf8');
for (const [file, content] of rendered) {
  fs.writeFileSync(path.join(base, file), content, 'utf8');
}
console.log(`Generadas ${pages.length} páginas, ${Object.keys(files).length} archivos y modelo con ${model.tables.length} tablas y ${model.refs.length} relaciones.`);
