(() => {
  try {
    if (sessionStorage.getItem('documentacion-sesion') !== 'activa' ||
        !localStorage.getItem('documentacion-admin')) {
      document.documentElement.hidden = true;
      location.replace('index.html');
      return;
    }
  } catch (error) {
    document.documentElement.hidden = true;
    location.replace('index.html');
    return;
  }

  document.addEventListener('DOMContentLoaded', () => {
    document.getElementById('cerrar-sesion').addEventListener('click', () => {
      try {
        sessionStorage.removeItem('documentacion-sesion');
        location.replace('index.html');
      } catch (error) {
        alert('No se pudo cerrar la sesión. Comprueba el almacenamiento del navegador.');
      }
    });
  });
})();
