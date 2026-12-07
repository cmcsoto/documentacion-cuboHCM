(() => {
  const key = new URLSearchParams(location.search).get('archivo');
  const files = window.ARCHIVOS_DOCUMENTACION;
  const error = document.getElementById('file-error');
  if (!files || !key || !Object.hasOwn(files, key)) {
    error.textContent = 'No se encontró el archivo en el visor. Regenera la documentación si el archivo fue añadido o modificado.';
    error.hidden = false;
    return;
  }
  const file = files[key];
  const name = decodeURIComponent(key.split('/').pop());
  document.title = `${name} | Documentación hospitalaria`;
  document.getElementById('file-name').textContent = name;
  document.getElementById('file-path').textContent = `Ruta: ${decodeURIComponent(key)}`;
  const original = document.getElementById('file-original');
  const content = document.getElementById('file-content');
  if (file.available === false) {
    const notice = document.createElement('p');
    notice.textContent = file.text;
    content.append(notice);
    return;
  }
  original.href = key;
  original.hidden = false;
  if (file.sql) {
    content.innerHTML = file.highlighted;
  } else {
    const pre = document.createElement('pre');
    const code = document.createElement('code');
    code.textContent = file.text;
    pre.append(code);
    content.append(pre);
  }
})();
