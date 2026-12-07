(() => {
  const accountKey = 'documentacion-admin';
  const sessionKey = 'documentacion-sesion';
  const initialHash = 'c9f2fa42d8750a85724d13ffd59b779c5ecd03f7d2fdd7670dd1ef044ecee104';
  const iterations = 310000;
  const loginForm = document.getElementById('login-form');
  const changeForm = document.getElementById('cambio-form');
  const errorMessage = document.getElementById('login-error');
  const password = document.getElementById('contrasena');
  const newPassword = document.getElementById('nueva');
  const confirmation = document.getElementById('confirmacion');
  const encoder = new TextEncoder();
  let changingPassword = false;

  function showError(message) {
    errorMessage.textContent = message;
    errorMessage.hidden = false;
  }

  function account() {
    const stored = localStorage.getItem(accountKey);
    if (stored === null) return null;
    const value = JSON.parse(stored);
    if (!value || value.version !== 1 || value.iterations !== iterations ||
        !/^[0-9a-f]{32}$/.test(value.salt) || !/^[0-9a-f]{64}$/.test(value.hash)) {
      throw new Error('Datos de acceso inválidos');
    }
    return value;
  }

  function toHex(bytes) {
    return Array.from(new Uint8Array(bytes), byte => byte.toString(16).padStart(2, '0')).join('');
  }

  async function initialPassword(value) {
    return toHex(await crypto.subtle.digest('SHA-256', encoder.encode(value))) === initialHash;
  }

  async function passwordHash(value, salt, count) {
    const key = await crypto.subtle.importKey('raw', encoder.encode(value), 'PBKDF2', false, ['deriveBits']);
    const bytes = Uint8Array.from(salt.match(/../g), pair => parseInt(pair, 16));
    return toHex(await crypto.subtle.deriveBits({
      name: 'PBKDF2', hash: 'SHA-256', salt: bytes, iterations: count
    }, key, 256));
  }

  function enter() {
    sessionStorage.setItem(sessionKey, 'activa');
    location.replace('inicio.html');
  }

  try {
    if (!window.isSecureContext || !window.crypto || !crypto.subtle) {
      throw new Error('Se requiere un contexto seguro');
    }
    const savedAccount = account();
    if (sessionStorage.getItem(sessionKey) === 'activa' && savedAccount) {
      location.replace('inicio.html');
      return;
    }
    sessionStorage.removeItem(sessionKey);
  } catch (error) {
    showError('No se puede utilizar el acceso local. Comprueba los datos y el almacenamiento del navegador y abre el sitio en localhost o HTTPS.');
    loginForm.hidden = true;
    return;
  }

  loginForm.addEventListener('submit', async event => {
    event.preventDefault();
    errorMessage.hidden = true;
    const button = loginForm.querySelector('button');
    button.disabled = true;
    try {
      const savedAccount = account();
      const valid = savedAccount
        ? await passwordHash(password.value, savedAccount.salt, savedAccount.iterations) === savedAccount.hash
        : await initialPassword(password.value);
      if (document.getElementById('usuario').value !== 'admin' || !valid) {
        showError('Usuario o contraseña incorrectos.');
        return;
      }
      password.value = '';
      if (savedAccount) {
        enter();
      } else {
        changingPassword = true;
        loginForm.hidden = true;
        changeForm.hidden = false;
        document.getElementById('login-title').textContent = 'Cambia tu contraseña';
        document.getElementById('login-description').textContent = 'Antes de continuar, crea una contraseña para este navegador.';
        newPassword.focus();
      }
    } catch (error) {
      showError('No se pudo verificar el acceso. Comprueba el almacenamiento y la configuración del navegador.');
    } finally {
      button.disabled = false;
    }
  });

  changeForm.addEventListener('submit', async event => {
    event.preventDefault();
    errorMessage.hidden = true;
    const button = changeForm.querySelector('button');
    button.disabled = true;
    try {
      if (!changingPassword || account()) {
        throw new Error('El estado de acceso ha cambiado');
      }
      if (newPassword.value !== confirmation.value) {
        showError('Las contraseñas no coinciden.');
        return;
      }
      if (newPassword.value.length < 8 || await initialPassword(newPassword.value)) {
        showError('Elige una contraseña de al menos 8 caracteres, distinta de la inicial.');
        return;
      }
      const salt = toHex(crypto.getRandomValues(new Uint8Array(16)));
      const hash = await passwordHash(newPassword.value, salt, iterations);
      localStorage.setItem(accountKey, JSON.stringify({ version: 1, iterations, salt, hash }));
      newPassword.value = '';
      confirmation.value = '';
      enter();
    } catch (error) {
      showError('No se pudo guardar la contraseña. Comprueba el almacenamiento y la configuración del navegador.');
    } finally {
      button.disabled = false;
    }
  });
})();
